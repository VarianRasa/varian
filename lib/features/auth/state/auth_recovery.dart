import 'dart:async';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_url_cleanup.dart';

/// The callback categories that can be safely presented to the user.
///
/// Callback credentials are deliberately represented as booleans in
/// [AuthCallback]. The raw URI is used only for the one SDK exchange and is
/// never retained in application state or diagnostics.
enum AuthCallbackKind {
  none,
  signIn,
  passwordRecovery,
  accessDenied,
  expired,
  malformed,
}

class AuthCallback {
  final Uri uri;
  final AuthCallbackKind kind;
  final bool hasCode;
  final bool hasAccessToken;
  final String? safeReturnPath;
  final String? errorCode;
  final String? errorDescription;

  const AuthCallback({
    required this.uri,
    required this.kind,
    required this.hasCode,
    required this.hasAccessToken,
    required this.safeReturnPath,
    required this.errorCode,
    required this.errorDescription,
  });

  bool get isAuthCallback => kind != AuthCallbackKind.none;

  String get message => messageFor('en');

  String messageFor(String languageCode) => messageForKind(kind, languageCode);

  static String messageForKind(AuthCallbackKind kind, String languageCode) {
    final indonesian = languageCode.toLowerCase().startsWith('id');
    switch (kind) {
      case AuthCallbackKind.passwordRecovery:
        return indonesian
            ? 'Tautan pemulihan diterima. Buat kata sandi baru untuk melanjutkan.'
            : 'Recovery link accepted. Set a new password to continue.';
      case AuthCallbackKind.accessDenied:
        return indonesian
            ? 'Tautan masuk ditolak. Minta tautan baru atau coba lagi.'
            : 'This sign-in link was denied. Request a new link or try again.';
      case AuthCallbackKind.expired:
        return indonesian
            ? 'Tautan pemulihan tidak lagi valid. Minta tautan baru.'
            : 'This recovery link is no longer valid. Request a new one.';
      case AuthCallbackKind.malformed:
        return indonesian
            ? 'Tautan masuk tidak valid atau sudah digunakan. Minta tautan baru.'
            : 'This sign-in link is invalid or already used. Request a new link.';
      case AuthCallbackKind.signIn:
      case AuthCallbackKind.none:
        return '';
    }
  }

  @override
  String toString() =>
      'AuthCallback(kind: ${kind.name}, hasCode: $hasCode, '
      'hasAccessToken: $hasAccessToken, safeReturnPath: $safeReturnPath, '
      'errorCode: $errorCode)';
}

/// Parses callback metadata without exposing credentials or full callback URLs.
class AuthCallbackParser {
  const AuthCallbackParser._();

  static const _returnPathKeys = {'returnTo', 'next', 'redirectTo'};
  static const _safeReturnQueryKeys = {
    'projectId',
    'meetingId',
    'section',
    'embed',
    'stage',
  };

  static AuthCallback parse(Uri uri) {
    final parameters = _parameters(uri);
    final hasCode = _usableCallbackValue(parameters['code']);
    final hasAccessToken = _usableCallbackValue(parameters['access_token']);
    final type = parameters['type']?.trim().toLowerCase();
    final error = parameters['error']?.trim().toLowerCase();
    final errorCode = parameters['error_code']?.trim().toLowerCase();
    final errorDescription = parameters['error_description']?.trim();
    final safeReturnPath = _safeLocalPath(
      parameters['returnTo'] ?? parameters['next'] ?? parameters['redirectTo'],
    );

    AuthCallbackKind kind;
    if (parameters['encoding_error'] == 'malformed' ||
        parameters['fragment_error'] == 'malformed') {
      kind = AuthCallbackKind.malformed;
    } else if ((type == 'recovery' || type == 'passwordrecovery') &&
        (hasCode || hasAccessToken)) {
      kind = AuthCallbackKind.passwordRecovery;
    } else if (_isExpired(errorCode, error, errorDescription)) {
      kind = AuthCallbackKind.expired;
    } else if (error == 'access_denied' || errorCode == 'access_denied') {
      kind = AuthCallbackKind.accessDenied;
    } else if (hasCode || hasAccessToken) {
      kind = type == 'recovery'
          ? AuthCallbackKind.passwordRecovery
          : AuthCallbackKind.signIn;
    } else if (_looksLikeCallback(parameters)) {
      kind = AuthCallbackKind.malformed;
    } else {
      kind = AuthCallbackKind.none;
    }

    return AuthCallback(
      uri: cleanedUri(uri),
      kind: kind,
      hasCode: hasCode,
      hasAccessToken: hasAccessToken,
      safeReturnPath: safeReturnPath,
      errorCode: _safeErrorCode(errorCode ?? error),
      // Descriptions are third-party input and may contain credentials.
      errorDescription: null,
    );
  }

  /// Removes callback credentials and error details while preserving a safe
  /// local return path when one was supplied by the application.
  static Uri cleanedUri(Uri uri) {
    final parameters = _parameters(uri);
    final candidateKey = _returnPathKeys.firstWhere(
      (key) => _safeLocalPath(parameters[key]) != null,
      orElse: () => '',
    );
    final candidate = candidateKey.isEmpty
        ? null
        : _safeLocalPath(parameters[candidateKey]);
    final cleaned = Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: uri.path,
      queryParameters: candidate == null ? const {} : {'returnTo': candidate},
      fragment: '',
    );
    return Uri.parse(_stripEmptySuffix(cleaned.toString()));
  }

  static bool isAuthCallbackUri(Uri uri) => parse(uri).isAuthCallback;

  static String? safeLocalPath(String? value) => _safeLocalPath(value);

  static Map<String, String> _parameters(Uri uri) {
    final parameters = <String, String>{};
    try {
      parameters.addAll(uri.queryParameters);
    } on FormatException {
      parameters['encoding_error'] = 'malformed';
    } on ArgumentError {
      parameters['encoding_error'] = 'malformed';
    }
    if (_hasMalformedEncoding(uri.query)) {
      parameters['encoding_error'] = 'malformed';
    }
    if (uri.fragment.isEmpty) return parameters;
    final fragmentQuery = _fragmentQuery(uri.fragment);
    if (_hasMalformedEncoding(uri.fragment) ||
        _hasMalformedEncoding(fragmentQuery)) {
      parameters['encoding_error'] = 'malformed';
    }
    try {
      parameters.addAll(Uri.splitQueryString(fragmentQuery));
    } on FormatException {
      // A malformed fragment is still an auth-shaped callback and will be
      // rendered as a safe malformed-link state.
      parameters['fragment_error'] = 'malformed';
    } on ArgumentError {
      parameters['fragment_error'] = 'malformed';
    }
    if (parameters.values.any((value) => value.contains('\uFFFD'))) {
      parameters['encoding_error'] = 'malformed';
    }
    return parameters;
  }

  static String _fragmentQuery(String fragment) {
    final queryStart = fragment.indexOf('?');
    return queryStart < 0 ? fragment : fragment.substring(queryStart + 1);
  }

  static bool _hasMalformedEncoding(String value) {
    for (var index = 0; index < value.length; index++) {
      if (value.codeUnitAt(index) != 0x25) continue;
      if (index + 2 >= value.length ||
          !_isHexDigit(value.codeUnitAt(index + 1)) ||
          !_isHexDigit(value.codeUnitAt(index + 2))) {
        return true;
      }
      index += 2;
    }
    return false;
  }

  static bool _isHexDigit(int codeUnit) =>
      (codeUnit >= 0x30 && codeUnit <= 0x39) ||
      (codeUnit >= 0x41 && codeUnit <= 0x46) ||
      (codeUnit >= 0x61 && codeUnit <= 0x66);

  static bool _looksLikeCallback(Map<String, String> parameters) =>
      parameters.keys.any(
        (key) =>
            key == 'type' ||
            key == 'error' ||
            key == 'error_code' ||
            key == 'error_description' ||
            key == 'code' ||
            key == 'access_token' ||
            key == 'refresh_token' ||
            key == 'expires_in' ||
            key == 'fragment_error' ||
            key == 'encoding_error',
      );

  static bool _isExpired(
    String? errorCode,
    String? error,
    String? description,
  ) {
    final value = [
      errorCode,
      error,
      description,
    ].whereType<String>().join(' ').toLowerCase();
    return value.contains('otp_expired') ||
        value.contains('expired') ||
        value.contains('invalid_grant') ||
        value.contains('link_invalid');
  }

  static String? _safeLocalPath(String? value) {
    final candidate = value?.trim();
    if (candidate == null ||
        candidate.isEmpty ||
        candidate.startsWith('//') ||
        candidate.codeUnits.any((code) => code <= 0x20 || code == 0x7f)) {
      return null;
    }
    final parsed = Uri.tryParse(candidate);
    if (parsed == null ||
        parsed.hasScheme ||
        parsed.hasAuthority ||
        !candidate.startsWith('/') ||
        candidate.startsWith('/\\') ||
        parsed.pathSegments.any(
          (segment) => segment == '..' || segment == '.',
        )) {
      return null;
    }
    final safeQuery = <String, List<String>>{};
    final queryParametersAll = <String, List<String>>{};
    try {
      queryParametersAll.addAll(parsed.queryParametersAll);
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
    for (final key in _safeReturnQueryKeys) {
      final values = queryParametersAll[key];
      if (values != null && values.isNotEmpty) {
        safeQuery[key] = values;
      }
    }
    return _stripEmptySuffix(
      Uri(
        path: parsed.path,
        queryParameters: safeQuery.map(
          (key, values) => MapEntry(
            key,
            values.length == 1 ? values.single : values.join(','),
          ),
        ),
      ).toString(),
    );
  }

  static String _stripEmptySuffix(String value) {
    var result = value;
    while (result.endsWith('?') || result.endsWith('#')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  static String? _safeErrorCode(String? value) {
    const allowed = {
      'access_denied',
      'invalid_grant',
      'invalid_request',
      'link_invalid',
      'otp_expired',
      'server_error',
      'temporarily_unavailable',
    };
    return value != null && allowed.contains(value) ? value : null;
  }

  static bool _usableCallbackValue(String? value) {
    final candidate = value?.trim();
    return candidate != null &&
        candidate.isNotEmpty &&
        !candidate.contains('%') &&
        !candidate.contains(RegExp(r'[\u0000-\u001f\u007f\s]'));
  }
}

class PasswordResetCooldown {
  final Duration duration;
  DateTime? _startedAt;
  late Duration _activeDuration = duration;

  PasswordResetCooldown({this.duration = const Duration(seconds: 30)});

  bool get isActive => remainingAt(DateTime.now()) > Duration.zero;

  Duration remainingAt(DateTime now) {
    final startedAt = _startedAt;
    if (startedAt == null) return Duration.zero;
    final elapsed = now.difference(startedAt);
    final remaining = _activeDuration - elapsed;
    return remaining.isNegative ? Duration.zero : remaining;
  }

  bool tryStart({DateTime? now, Duration? retryAfter}) {
    final current = now ?? DateTime.now();
    if (remainingAt(current) > Duration.zero) return false;
    _activeDuration = retryAfter ?? duration;
    _startedAt = current;
    return true;
  }

  void clear() {
    _startedAt = null;
    _activeDuration = duration;
  }
}

class AuthReturnPathStore {
  const AuthReturnPathStore._();

  static const _key = 'auth_return_path';

  static Future<void> save(String? path) async {
    final safePath = AuthCallbackParser.safeLocalPath(path);
    final prefs = await SharedPreferences.getInstance();
    if (safePath == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, safePath);
    }
  }

  static Future<String?> consume() async {
    final prefs = await SharedPreferences.getInstance();
    final safePath = AuthCallbackParser.safeLocalPath(prefs.getString(_key));
    await prefs.remove(_key);
    return safePath;
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}

enum AuthCallbackStatus { idle, processing, recovery, signedIn, error }

class AuthCallbackSnapshot {
  final AuthCallbackStatus status;
  final AuthCallbackKind kind;
  final String? message;
  final String? returnPath;

  const AuthCallbackSnapshot({
    this.status = AuthCallbackStatus.idle,
    this.kind = AuthCallbackKind.none,
    this.message,
    this.returnPath,
  });

  AuthCallbackSnapshot copyWith({
    AuthCallbackStatus? status,
    AuthCallbackKind? kind,
    String? message,
    String? returnPath,
    bool clearMessage = false,
    bool clearReturnPath = false,
  }) => AuthCallbackSnapshot(
    status: status ?? this.status,
    kind: kind ?? this.kind,
    message: clearMessage ? null : message ?? this.message,
    returnPath: clearReturnPath ? null : returnPath ?? this.returnPath,
  );
}

/// Owns callback exchange for the app. Supabase URI detection is disabled so
/// this coordinator can clear handled URL parameters and render failures
/// without a duplicate SDK/custom callback race.
class AuthCallbackCoordinator extends StateNotifier<AuthCallbackSnapshot> {
  final SupabaseClient? Function() _clientProvider;
  final Future<void> Function()? _ensureReady;
  StreamSubscription<Uri>? _linkSubscription;
  final Set<String> _handledCallbackKeys = <String>{};
  bool _started = false;
  bool _processing = false;

  AuthCallbackCoordinator(this._clientProvider, {this._ensureReady})
    : super(const AuthCallbackSnapshot());

  Future<void> start({bool force = false}) async {
    if (_started && !force) return;
    if (force) {
      await _linkSubscription?.cancel();
      _linkSubscription = null;
    }
    _started = true;

    if (kIsWeb) {
      await handle(currentAuthUri());
      return;
    }

    final appLinks = AppLinks();
    _linkSubscription = appLinks.uriLinkStream.listen((uri) {
      unawaited(handle(uri));
    });
    try {
      final initialUri = await appLinks.getInitialLink();
      if (initialUri != null) await handle(initialUri);
    } catch (_) {
      // A platform without an initial URI remains usable for local work.
    }
  }

  Future<void> handle(Uri uri) async {
    final callback = AuthCallbackParser.parse(uri);
    if (!callback.isAuthCallback || _processing) return;
    final callbackKey = _callbackKey(uri);
    if (_handledCallbackKeys.contains(callbackKey)) {
      await clearHandledAuthUrl();
      state = const AuthCallbackSnapshot(
        status: AuthCallbackStatus.error,
        kind: AuthCallbackKind.malformed,
        message:
            'This sign-in link is invalid or already used. Request a new link.',
      );
      return;
    }
    _rememberCallback(callbackKey);

    _processing = true;
    state = AuthCallbackSnapshot(
      status: AuthCallbackStatus.processing,
      kind: callback.kind,
    );
    try {
      if (callback.kind == AuthCallbackKind.accessDenied ||
          callback.kind == AuthCallbackKind.expired ||
          callback.kind == AuthCallbackKind.malformed) {
        await clearHandledAuthUrl();
        state = AuthCallbackSnapshot(
          status: AuthCallbackStatus.error,
          kind: callback.kind,
          message: callback.message,
        );
        return;
      }

      var client = _clientProvider();
      final ensureReady = _ensureReady;
      if (client == null && ensureReady != null) {
        await ensureReady();
        client = _clientProvider();
      }
      if (client == null) {
        await clearHandledAuthUrl();
        state = const AuthCallbackSnapshot(
          status: AuthCallbackStatus.error,
          kind: AuthCallbackKind.malformed,
          message:
              'Cloud authentication is unavailable. Local projects remain available.',
        );
        return;
      }

      final response = await client.auth.getSessionFromUrl(uri);
      await clearHandledAuthUrl();
      if (callback.kind == AuthCallbackKind.passwordRecovery ||
          response.redirectType == 'recovery') {
        if (callback.safeReturnPath != null) {
          await AuthReturnPathStore.save(callback.safeReturnPath);
        }
        state = AuthCallbackSnapshot(
          status: AuthCallbackStatus.recovery,
          kind: AuthCallbackKind.passwordRecovery,
          message: callback.message,
        );
      } else {
        state = AuthCallbackSnapshot(
          status: AuthCallbackStatus.signedIn,
          kind: AuthCallbackKind.signIn,
          returnPath:
              await AuthReturnPathStore.consume() ?? callback.safeReturnPath,
        );
      }
    } on AuthException catch (error) {
      await clearHandledAuthUrl();
      final kind = _kindForAuthError(error);
      state = AuthCallbackSnapshot(
        status: AuthCallbackStatus.error,
        kind: kind,
        message: AuthCallback(
          uri: AuthCallbackParser.cleanedUri(uri),
          kind: kind,
          hasCode: callback.hasCode,
          hasAccessToken: callback.hasAccessToken,
          safeReturnPath: callback.safeReturnPath,
          errorCode: null,
          errorDescription: null,
        ).message,
      );
    } catch (_) {
      await clearHandledAuthUrl();
      state = const AuthCallbackSnapshot(
        status: AuthCallbackStatus.error,
        kind: AuthCallbackKind.malformed,
        message: 'This sign-in link could not be verified. Request a new one.',
      );
    } finally {
      _processing = false;
    }
  }

  void dismiss() {
    if (state.status == AuthCallbackStatus.idle) return;
    state = const AuthCallbackSnapshot();
  }

  String _callbackKey(Uri uri) =>
      sha256.convert(utf8.encode(uri.toString())).toString();

  void _rememberCallback(String key) {
    if (_handledCallbackKeys.length >= 32) {
      _handledCallbackKeys.remove(_handledCallbackKeys.first);
    }
    _handledCallbackKeys.add(key);
  }

  static AuthCallbackKind _kindForAuthError(AuthException error) {
    final code = '${error.code ?? ''} ${error.statusCode ?? ''}'.toLowerCase();
    final message = error.message.toLowerCase();
    if (code.contains('access_denied') || message.contains('access denied')) {
      return AuthCallbackKind.accessDenied;
    }
    if (code.contains('otp_expired') ||
        code.contains('expired') ||
        message.contains('expired') ||
        message.contains('invalid grant')) {
      return AuthCallbackKind.expired;
    }
    return AuthCallbackKind.malformed;
  }

  @override
  void dispose() {
    unawaited(_linkSubscription?.cancel());
    super.dispose();
  }
}

Future<void> clearHandledAuthUrl() => clearHandledAuthUrlPlatform();
