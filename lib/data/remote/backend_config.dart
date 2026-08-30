import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/ai/data/video_provider.dart';

String _webOpenAiApiKeySession = '';
String _webVideoApiKeySession = '';

enum ImageApiMode { auto, responses, chatCompletions, imagesGenerations }

class BackendConfig {
  final String supabaseUrl;
  final String supabaseAnonKey;
  final String openAiApiKey;
  final String openAiBaseUrl;
  final String openAiModel;
  final String openAiImageModel;
  final ImageApiMode imageApiMode;
  final String videoApiBaseUrl;
  final String videoApiKey;
  final String videoModel;
  final VideoProviderMode videoProviderMode;
  final String currentUserName;

  const BackendConfig({
    this.supabaseUrl = '',
    this.supabaseAnonKey = '',
    this.openAiApiKey = '',
    this.openAiBaseUrl = 'https://api.openai.com/v1',
    this.openAiModel = 'gpt-4o-mini',
    this.openAiImageModel = 'gpt-image-2',
    this.imageApiMode = ImageApiMode.auto,
    this.videoApiBaseUrl = '',
    this.videoApiKey = '',
    this.videoModel = '',
    this.videoProviderMode = VideoProviderMode.openAiVideos,
    this.currentUserName = 'Architect',
  });

  bool get isSupabaseConfigured =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  bool get isOpenAiConfigured {
    if (openAiApiKey.trim().isEmpty || openAiModel.trim().isEmpty) {
      return false;
    }
    try {
      normalizeOpenAiBaseUrl(openAiBaseUrl);
      return true;
    } on FormatException {
      return false;
    }
  }

  String get effectiveVideoApiKey =>
      videoApiKey.trim().isEmpty ? openAiApiKey.trim() : videoApiKey.trim();

  String get effectiveVideoBaseUrl {
    final value = videoApiBaseUrl.trim().isEmpty
        ? openAiBaseUrl
        : videoApiBaseUrl;
    final normalized = normalizeOpenAiBaseUrl(value);
    if (!kIsWeb) return normalized;
    final uri = Uri.tryParse(normalized);
    if (uri == null || uri.host.toLowerCase() != 'localhost') {
      return normalized;
    }
    return uri.replace(host: '127.0.0.1').toString();
  }

  bool get isVideoConfigured {
    if (videoProviderMode == VideoProviderMode.ffmpeg) return true;
    if (effectiveVideoApiKey.isEmpty || videoModel.trim().isEmpty) return false;
    try {
      effectiveVideoBaseUrl;
      return true;
    } on FormatException {
      return false;
    }
  }

  String? get webEndpointWarning {
    if (!kIsWeb) return null;
    final uri = Uri.tryParse(effectiveVideoBaseUrl);
    if (uri == null || uri.host.isEmpty) return null;
    final host = uri.host.toLowerCase();
    if (host == 'localhost' || host == '127.0.0.1' || host == '::1') {
      return 'Browser memakai localhost pada komputer pengguna. Pastikan server video berjalan di komputer ini dan mengizinkan CORS.';
    }
    if (uri.scheme == 'http' && Uri.base.scheme == 'https') {
      return 'Browser Web membutuhkan HTTPS atau same-origin proxy untuk endpoint video saat aplikasi dibuka melalui HTTPS.';
    }
    return null;
  }

  String _requestBaseUrl() {
    final baseUrl = normalizeOpenAiBaseUrl(openAiBaseUrl);
    if (!kIsWeb) return baseUrl;
    final uri = Uri.tryParse(baseUrl);
    if (uri == null || uri.host.toLowerCase() != 'localhost') return baseUrl;
    return uri.replace(host: '127.0.0.1').toString();
  }

  static String normalizeOpenAiBaseUrl(String value) {
    final raw = value.trim();
    if (raw.isEmpty) {
      return 'https://api.openai.com/v1';
    }

    final uri = Uri.tryParse(raw);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException(
        'AI base URL must be an http(s) URL without query parameters.',
      );
    }

    var path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    if (path.isEmpty) path = '/v1';
    return uri.replace(path: path).toString().replaceFirst(RegExp(r'/+$'), '');
  }

  static ImageApiMode parseImageApiMode(String? value) =>
      ImageApiMode.values.firstWhere(
        (mode) => mode.name == value,
        orElse: () => ImageApiMode.auto,
      );

  static VideoProviderMode parseVideoProviderMode(String? value) =>
      VideoProviderMode.values.firstWhere(
        (mode) => mode.name == value,
        orElse: () => VideoProviderMode.openAiVideos,
      );

  BackendConfig normalized() => copyWith(
    openAiBaseUrl: normalizeOpenAiBaseUrl(openAiBaseUrl),
    openAiApiKey: openAiApiKey.trim(),
    openAiModel: openAiModel.trim(),
    openAiImageModel: openAiImageModel.trim().isEmpty
        ? 'gpt-image-2'
        : openAiImageModel.trim(),
    imageApiMode: imageApiMode,
    videoApiBaseUrl: videoApiBaseUrl.trim().isEmpty
        ? ''
        : normalizeOpenAiBaseUrl(videoApiBaseUrl),
    videoApiKey: videoApiKey.trim(),
    videoModel: videoModel.trim(),
    videoProviderMode: videoProviderMode,
    supabaseUrl: supabaseUrl.trim(),
    supabaseAnonKey: supabaseAnonKey.trim(),
    currentUserName: currentUserName.trim().isEmpty
        ? 'Architect'
        : currentUserName.trim(),
  );

  BackendConfig copyWith({
    String? supabaseUrl,
    String? supabaseAnonKey,
    String? openAiApiKey,
    String? openAiBaseUrl,
    String? openAiModel,
    String? openAiImageModel,
    ImageApiMode? imageApiMode,
    String? videoApiBaseUrl,
    String? videoApiKey,
    String? videoModel,
    VideoProviderMode? videoProviderMode,
    String? currentUserName,
  }) {
    return BackendConfig(
      supabaseUrl: supabaseUrl ?? this.supabaseUrl,
      supabaseAnonKey: supabaseAnonKey ?? this.supabaseAnonKey,
      openAiApiKey: openAiApiKey ?? this.openAiApiKey,
      openAiBaseUrl: openAiBaseUrl ?? this.openAiBaseUrl,
      openAiModel: openAiModel ?? this.openAiModel,
      openAiImageModel: openAiImageModel ?? this.openAiImageModel,
      imageApiMode: imageApiMode ?? this.imageApiMode,
      videoApiBaseUrl: videoApiBaseUrl ?? this.videoApiBaseUrl,
      videoApiKey: videoApiKey ?? this.videoApiKey,
      videoModel: videoModel ?? this.videoModel,
      videoProviderMode: videoProviderMode ?? this.videoProviderMode,
      currentUserName: currentUserName ?? this.currentUserName,
    );
  }

  /// Test an OpenAI-compatible endpoint and the configured chat model.
  Future<List<String>> discoverImageModels([
    http.Client? injectedClient,
  ]) async {
    if (openAiApiKey.trim().isEmpty) return const [];

    final client = injectedClient ?? http.Client();
    try {
      final baseUrl = _requestBaseUrl();
      final response = await client
          .get(
            Uri.parse('$baseUrl/models'),
            headers: {'Authorization': 'Bearer ${openAiApiKey.trim()}'},
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const [];
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['data'] is! List) return const [];

      final models = <String>[];
      for (final item in decoded['data'] as List) {
        if (item is! Map) continue;
        final id = item['id']?.toString().trim();
        final capabilities = item['capabilities'];
        final advertisesImage =
            capabilities is List &&
            capabilities.any(
              (value) => value.toString().toLowerCase().contains('image'),
            );
        if (id != null &&
            id.isNotEmpty &&
            (advertisesImage || _looksLikeImageModel(id))) {
          models.add(id);
        }
      }
      return models.toSet().toList()..sort();
    } catch (_) {
      return const [];
    } finally {
      if (injectedClient == null) client.close();
    }
  }

  static bool _looksLikeImageModel(String modelId) {
    final id = modelId.toLowerCase();
    return id.contains('gpt-image') ||
        id.contains('image') ||
        id.contains('dall-e') ||
        id.contains('flux') ||
        id.contains('stable-diffusion') ||
        id.contains('stable_diffusion') ||
        id.contains('sdxl') ||
        id.contains('imagen') ||
        id.contains('ideogram') ||
        id.contains('midjourney');
  }

  Future<(bool, String?)> testOpenAiConnection() async {
    if (openAiApiKey.trim().isEmpty) {
      return (false, 'OpenAI API Key is empty.');
    }

    final String baseUrl;
    try {
      baseUrl = _requestBaseUrl();
    } on FormatException catch (error) {
      return (false, error.message);
    }

    final client = http.Client();
    try {
      final headers = {
        'Authorization': 'Bearer ${openAiApiKey.trim()}',
        'Content-Type': 'application/json',
      };
      final modelsResponse = await client
          .get(Uri.parse('$baseUrl/models'), headers: headers)
          .timeout(const Duration(seconds: 10));

      if (modelsResponse.statusCode >= 200 && modelsResponse.statusCode < 300) {
        return (true, null);
      }

      // Some local providers do not implement /models. Verify the configured
      // model through the smallest chat request instead.
      final chatResponse = await client
          .post(
            Uri.parse('$baseUrl/chat/completions'),
            headers: headers,
            body: jsonEncode({
              'model': openAiModel.trim(),
              'messages': [
                {'role': 'user', 'content': 'ping'},
              ],
              'max_tokens': 1,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (chatResponse.statusCode >= 200 && chatResponse.statusCode < 300) {
        return (true, null);
      }

      final detail = chatResponse.body.trim().isEmpty
          ? 'HTTP ${chatResponse.statusCode}'
          : 'HTTP ${chatResponse.statusCode}: ${chatResponse.body.trim()}';
      return (false, 'AI endpoint rejected the configured model. $detail');
    } catch (error) {
      if (error is TimeoutException) {
        return (
          false,
          'AI endpoint timed out. Verify the server is reachable.',
        );
      }
      if (error is http.ClientException) {
        return (
          false,
          'Browser could not reach the AI endpoint. Verify CORS, HTTPS, and localhost reachability.',
        );
      }
      return (
        false,
        'AI endpoint connection failed. Verify the URL and server.',
      );
    } finally {
      client.close();
    }
  }
}

final backendConfigProvider =
    StateNotifierProvider<BackendConfigNotifier, BackendConfig>((ref) {
      return BackendConfigNotifier();
    });

class BackendConfigNotifier extends StateNotifier<BackendConfig> {
  late final Future<void> ready;

  BackendConfigNotifier() : super(const BackendConfig()) {
    ready = loadConfig();
  }

  Future<void> waitUntilReady() => ready;

  static const _videoApiKeyStorageKey = 'video_api_key';
  static const _secureStorage = FlutterSecureStorage();

  Future<void> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    if (kIsWeb) {
      if (_webOpenAiApiKeySession.isEmpty) {
        _webOpenAiApiKeySession = prefs.getString('cfg_openai_key') ?? '';
      }
      if (_webVideoApiKeySession.isEmpty) {
        _webVideoApiKeySession = prefs.getString('cfg_video_key') ?? '';
      }
      await prefs.remove('cfg_openai_key');
      await prefs.remove('cfg_video_key');
    }
    final openAiApiKey = kIsWeb
        ? _webOpenAiApiKeySession
        : await _readNativeKey(
            prefs,
            secureKey: 'openai_api_key',
            legacyKey: 'cfg_openai_key',
          );
    final videoApiKey = kIsWeb
        ? _webVideoApiKeySession
        : await _readNativeKey(
            prefs,
            secureKey: _videoApiKeyStorageKey,
            legacyKey: 'cfg_video_key',
          );
    final loaded = BackendConfig(
      supabaseUrl: prefs.getString('cfg_supabase_url') ?? '',
      supabaseAnonKey: prefs.getString('cfg_supabase_anon_key') ?? '',
      openAiApiKey: openAiApiKey,
      openAiBaseUrl:
          prefs.getString('cfg_openai_base') ?? 'https://api.openai.com/v1',
      openAiModel: prefs.getString('cfg_openai_model') ?? 'gpt-4o-mini',
      openAiImageModel:
          prefs.getString('cfg_openai_image_model') ?? 'gpt-image-2',
      imageApiMode: BackendConfig.parseImageApiMode(
        prefs.getString('cfg_openai_image_api_mode'),
      ),
      videoApiBaseUrl: prefs.getString('cfg_video_base') ?? '',
      videoApiKey: videoApiKey,
      videoModel: prefs.getString('cfg_video_model') ?? '',
      videoProviderMode: BackendConfig.parseVideoProviderMode(
        prefs.getString('cfg_video_mode'),
      ),
      currentUserName: prefs.getString('cfg_user_name') ?? 'Architect',
    );
    state = loaded.normalized();
  }

  Future<String> _readNativeKey(
    SharedPreferences prefs, {
    required String secureKey,
    required String legacyKey,
  }) async {
    try {
      final secureValue = await _secureStorage.read(key: secureKey);
      if (secureValue != null && secureValue.isNotEmpty) return secureValue;
      final legacyValue = prefs.getString(legacyKey) ?? '';
      if (legacyValue.isNotEmpty) {
        await _secureStorage.write(key: secureKey, value: legacyValue);
        await prefs.remove(legacyKey);
      }
      return legacyValue;
    } catch (_) {
      return '';
    }
  }

  Future<void> saveConfig(BackendConfig newConfig) async {
    final normalized = newConfig.normalized();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cfg_supabase_url', normalized.supabaseUrl);
    await prefs.setString('cfg_supabase_anon_key', normalized.supabaseAnonKey);
    if (kIsWeb) {
      _webOpenAiApiKeySession = normalized.openAiApiKey;
      _webVideoApiKeySession = normalized.videoApiKey;
    } else {
      try {
        await _secureStorage.write(
          key: 'openai_api_key',
          value: normalized.openAiApiKey,
        );
        await _secureStorage.write(
          key: _videoApiKeyStorageKey,
          value: normalized.videoApiKey,
        );
      } catch (_) {}
    }
    await prefs.setString('cfg_openai_base', normalized.openAiBaseUrl);
    await prefs.setString('cfg_openai_model', normalized.openAiModel);
    await prefs.setString(
      'cfg_openai_image_model',
      normalized.openAiImageModel,
    );
    await prefs.setString(
      'cfg_openai_image_api_mode',
      normalized.imageApiMode.name,
    );
    await prefs.setString('cfg_video_base', normalized.videoApiBaseUrl);
    await prefs.setString('cfg_video_model', normalized.videoModel);
    await prefs.setString('cfg_video_mode', normalized.videoProviderMode.name);
    await prefs.setString('cfg_user_name', normalized.currentUserName);
    state = normalized;
  }
}
