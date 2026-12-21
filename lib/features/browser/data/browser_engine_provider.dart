import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'browser_state_service.dart';

const String kDefaultChromeEngineUrl = 'http://127.0.0.1:9333';
const String kVarianReleasesUrl =
    'https://github.com/VarianRasa/varian/releases';
const String _kChromeEngineUrlPrefKey = 'varian_chrome_engine_url_v1';
const String _kChromeEngineTokenPrefKey = 'varian_chrome_engine_token_v1';

@immutable
class BrowserEngineState {
  final String httpUrl;
  final String authToken;
  final bool connected;
  final bool checking;
  final String engineLabel;
  final String profileDir;
  final String? error;

  const BrowserEngineState({
    this.httpUrl = kDefaultChromeEngineUrl,
    this.authToken = '',
    this.connected = false,
    this.checking = false,
    this.engineLabel = '',
    this.profileDir = '',
    this.error,
  });

  BrowserEngineState copyWith({
    String? httpUrl,
    String? authToken,
    bool? connected,
    bool? checking,
    String? engineLabel,
    String? profileDir,
    Object? error = _engineSentinel,
  }) => BrowserEngineState(
    httpUrl: httpUrl ?? this.httpUrl,
    authToken: authToken ?? this.authToken,
    connected: connected ?? this.connected,
    checking: checking ?? this.checking,
    engineLabel: engineLabel ?? this.engineLabel,
    profileDir: profileDir ?? this.profileDir,
    error: error == _engineSentinel ? this.error : error as String?,
  );
}

const Object _engineSentinel = Object();

/// Builds the authenticated live MP3 audio stream URL for a Docker Chrome Engine.
String buildChromeAudioUrl(String httpBase, {String? authToken}) {
  final base = Uri.parse(httpBase.trim().replaceAll(RegExp(r'/+$'), ''));
  final qp = <String, String>{
    if (authToken != null && authToken.trim().isNotEmpty)
      'token': authToken.trim(),
  };
  return base
      .replace(path: '/audio', queryParameters: qp.isEmpty ? null : qp)
      .toString();
}

/// Converts an HTTP(S) Chrome Bridge base URL into a WebSocket `/session` URL,
/// attaching [authToken] when connecting to a secured remote Docker engine.
String buildChromeSessionWsUrl(
  String httpBase, {
  required String url,
  String? tabId,
  String? authToken,
  required int width,
  required int height,
}) {
  final base = Uri.parse(httpBase.trim().replaceAll(RegExp(r'/+$'), ''));
  final wsScheme = base.scheme == 'https' ? 'wss' : 'ws';
  final qp = <String, String>{
    'url': url,
    'w': width.clamp(240, 1920).toString(),
    'h': height.clamp(200, 1280).toString(),
    if (tabId != null && tabId.isNotEmpty) 'tabId': tabId,
    if (authToken != null && authToken.trim().isNotEmpty)
      'token': authToken.trim(),
  };
  return base
      .replace(scheme: wsScheme, path: '/session', queryParameters: qp)
      .toString();
}

class BrowserEngineNotifier extends StateNotifier<BrowserEngineState> {
  final http.Client _client;

  BrowserEngineNotifier({http.Client? client, bool autoProbe = true})
    : _client = client ?? http.Client(),
      super(const BrowserEngineState()) {
    if (autoProbe) {
      _hydrateAndProbe();
    }
  }

  Map<String, String> get _authHeaders => state.authToken.trim().isEmpty
      ? const {}
      : {'Authorization': 'Bearer ${state.authToken.trim()}'};

  Future<void> _hydrateAndProbe() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_kChromeEngineUrlPrefKey);
      final savedToken = prefs.getString(_kChromeEngineTokenPrefKey);
      state = state.copyWith(
        httpUrl: (savedUrl != null && savedUrl.trim().isNotEmpty)
            ? savedUrl.trim()
            : state.httpUrl,
        authToken: savedToken?.trim() ?? '',
      );
    } catch (_) {}
    await probe();
  }

  Future<void> setEngineConfig(String rawUrl, {String? authToken}) async {
    var normalized = rawUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (normalized.isEmpty) return;
    if (!normalized.contains('://')) {
      normalized = 'http://$normalized';
    }
    final uri = Uri.tryParse(normalized);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      state = state.copyWith(
        connected: false,
        error: 'Enter a valid http:// or https:// Chrome Engine URL.',
      );
      return;
    }
    final nextToken = authToken?.trim() ?? state.authToken;
    state = state.copyWith(
      httpUrl: normalized,
      authToken: nextToken,
      error: null,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kChromeEngineUrlPrefKey, normalized);
      await prefs.setString(_kChromeEngineTokenPrefKey, nextToken);
    } catch (_) {}
    await probe();
  }

  Future<void> setEngineUrl(String rawUrl) => setEngineConfig(rawUrl);

  Future<bool> probe() async {
    state = state.copyWith(checking: true, error: null);
    try {
      final uri = Uri.parse('${state.httpUrl}/health');
      final resp = await _client
          .get(uri, headers: _authHeaders)
          .timeout(const Duration(seconds: 2));
      if (resp.statusCode == 200) {
        final map = jsonDecode(resp.body) as Map<String, dynamic>;
        if (map['ok'] == true) {
          state = state.copyWith(
            connected: true,
            checking: false,
            engineLabel: (map['engine'] ?? 'Chromium').toString(),
            profileDir: (map['profileDir'] ?? '').toString(),
            error: null,
          );
          return true;
        }
      }
      if (resp.statusCode == 401) {
        state = state.copyWith(
          connected: false,
          checking: false,
          error: 'Unauthorized. Check your Chrome Engine Access Token.',
        );
        return false;
      }
      state = state.copyWith(
        connected: false,
        checking: false,
        error: 'Chrome Engine responded with HTTP ${resp.statusCode}.',
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        connected: false,
        checking: false,
        error: 'Chrome Engine not reachable at ${state.httpUrl}.',
      );
      return false;
    }
  }

  /// Syncs real Chrome bookmarks directly from the persistent Chrome profile.
  Future<List<BrowserBookmark>> fetchProfileBookmarks() async {
    try {
      final uri = Uri.parse('${state.httpUrl}/bookmarks');
      final resp = await _client
          .get(uri, headers: _authHeaders)
          .timeout(const Duration(seconds: 3));
      if (resp.statusCode != 200) return const [];
      final map = jsonDecode(resp.body) as Map<String, dynamic>;
      final raw = (map['bookmarks'] as List?) ?? const [];
      return [
        for (final item in raw)
          if (item is Map && item['url'] != null)
            BrowserBookmark(
              id: 'chrome-${item['url'].hashCode}',
              title: (item['title'] ?? '').toString(),
              url: item['url'].toString(),
              folder: (item['folder'] ?? 'Chrome').toString(),
            ),
      ];
    } catch (_) {
      return const [];
    }
  }
}

final browserEngineProvider =
    StateNotifierProvider<BrowserEngineNotifier, BrowserEngineState>(
      (ref) => BrowserEngineNotifier(),
    );
