import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/remote/backend_config.dart';
import '../../../domain/models/ai_job.dart';
import '../../../domain/models/connector_edge.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import 'video_artifact_store.dart';
import 'video_media_validation.dart';
import 'video_provider.dart';
import '../../link_card/domain/link_url_policy.dart';

final aiServiceProvider = Provider<AIService>((ref) {
  final config = ref.watch(backendConfigProvider);
  final provider =
      config.videoProviderMode == VideoProviderMode.openAiVideos &&
          config.isVideoConfigured
      ? OpenAiVideosProviderClient(
          baseUrl: config.effectiveVideoBaseUrl,
          apiKey: config.effectiveVideoApiKey,
          model: config.videoModel,
        )
      : null;
  return AIService(config, null, null, provider, createVideoArtifactStore());
});

class AIService {
  final BackendConfig _config;
  final http.Client? _injectedClient;
  final VideoProviderClient? _videoProvider;
  final VideoArtifactStore? _videoArtifactStore;
  final Future<void> Function(Duration) _videoPollDelay;

  AIService([
    BackendConfig? config,
    http.Client? client,
    bool? webOverride,
    VideoProviderClient? videoProvider,
    VideoArtifactStore? videoArtifactStore,
    Future<void> Function(Duration)? videoPollDelay,
  ]) : _config = config ?? const BackendConfig(),
       _injectedClient = client,
       _isWeb = webOverride ?? kIsWeb,
       _videoProvider = videoProvider,
       _videoArtifactStore = videoArtifactStore,
       _videoPollDelay = videoPollDelay ?? Future<void>.delayed;

  final bool _isWeb;

  Future<AIJob> executeJob(AIJob job, List<CanvasNode> currentNodes) async {
    if (_isVideoCapability(job.capability)) {
      return _handleRemoteVideo(job);
    }
    if (_isUnsupportedVideoCapability(job.capability)) {
      return _failed(
        job,
        'Only imageToVideo is supported by the configured video provider.',
      );
    }
    if (_config.openAiApiKey.trim().isEmpty) {
      return _executeSimulatedRemoteJob(job, currentNodes);
    }
    if (!_config.isOpenAiConfigured) {
      return _failed(
        job,
        'AI configuration is invalid. Check the API base URL and model.',
      );
    }

    try {
      return await _executeRemoteAIJob(job, currentNodes);
    } catch (error) {
      return _failed(job, _errorText(error));
    }
  }

  bool _isVideoCapability(AICapability capability) =>
      capability == AICapability.imageToVideo;

  bool _isUnsupportedVideoCapability(AICapability capability) =>
      capability == AICapability.videoFromImage ||
      capability == AICapability.firstLastFrame ||
      capability == AICapability.cameraMotion ||
      capability == AICapability.animateObject ||
      capability == AICapability.videoRestyle;

  String _videoPrompt(AIJob job) {
    final prompt = job.prompt.trim();
    final cameraMotion = job.creativeParams?.cameraMotionType?.trim();
    if (cameraMotion == null || cameraMotion.isEmpty) return prompt;
    return '$prompt. Camera motion: $cameraMotion.';
  }

  Future<AIJob> _handleRemoteVideo(AIJob job) async {
    if (_config.videoProviderMode == VideoProviderMode.ffmpeg) {
      return _failed(
        job,
        'FFmpeg fallback is not available in this build. Configure a Videos API provider.',
      );
    }
    if (!_config.isVideoConfigured) {
      return _failed(
        job,
        'Video provider is not configured. Add a video API key and model.',
      );
    }

    final _VideoImageSource? source;
    try {
      source = await _resolveVideoImage(job);
    } on _AIRequestException catch (error) {
      return _failed(job, error.message);
    }
    if (source == null) {
      return _failed(job, 'Select an image with a readable source first.');
    }

    final provider =
        _videoProvider ??
        OpenAiVideosProviderClient(
          baseUrl: _config.effectiveVideoBaseUrl,
          apiKey: _config.effectiveVideoApiKey,
          model: _config.videoModel,
          client: _injectedClient,
        );
    final store = _videoArtifactStore ?? createVideoArtifactStore();

    try {
      final videoPrompt = _videoPrompt(job);
      var providerJob = await provider.createImageToVideo(
        imageBytes: source.bytes,
        imageMimeType: source.mimeType,
        prompt: videoPrompt,
        duration: '4',
        aspectRatio: '16:9',
      );
      if (providerJob.status == 'failed' ||
          providerJob.status == 'canceled' ||
          providerJob.status == 'cancelled') {
        return _failed(
          job,
          providerJob.errorMessage ??
              'Video provider failed to generate the video.',
        );
      }

      for (var attempt = 0; attempt <= 150; attempt++) {
        if (providerJob.status == 'completed') {
          final bytes = await provider.downloadContent(providerJob.requestId);
          final artifact = await store.save(
            bytes,
            fileName: 'varian-${job.id}.mp4',
          );
          return job.copyWith(
            status: AIJobStatus.completed,
            isSimulated: false,
            resultVideoPath: artifact.path,
            resultVideoUrl: artifact.url,
            resultVideoReference: artifact.reference,
            resultText:
                'Video generation completed by the configured provider.',
            updatedAt: DateTime.now(),
          );
        }
        if (providerJob.status == 'failed' ||
            providerJob.status == 'canceled' ||
            providerJob.status == 'cancelled') {
          return _failed(
            job,
            providerJob.errorMessage ??
                'Video provider failed to generate the video.',
          );
        }
        if (providerJob.status != 'queued' &&
            providerJob.status != 'in_progress') {
          return _failed(job, 'Video provider returned an unsupported status.');
        }
        if (attempt == 150) break;
        await _videoPollDelay(const Duration(seconds: 2));
        providerJob = await provider.poll(providerJob.requestId);
      }
      return _failed(job, 'Video generation timed out after 5 minutes.');
    } on VideoProviderException catch (error) {
      final requestId = error.providerRequestId;
      final message = requestId == null || requestId.isEmpty
          ? error.message
          : '${error.message} Request ID: $requestId';
      return _failed(job, message);
    } on TimeoutException {
      return _failed(job, 'Video generation timed out. Try again.');
    } catch (_) {
      return _failed(
        job,
        'Video generation request failed. Check the video provider.',
      );
    }
  }

  Future<_VideoImageSource?> _resolveVideoImage(AIJob job) async {
    final params = job.creativeParams;
    final raw = params?.sourceImageBase64?.trim();
    if (raw != null && raw.isNotEmpty) {
      final comma = raw.indexOf(',');
      final encoded = comma >= 0 ? raw.substring(comma + 1) : raw;
      final Uint8List bytes;
      try {
        bytes = Uint8List.fromList(base64Decode(encoded));
      } catch (_) {
        throw const _AIRequestException(
          'The selected image base64 is invalid.',
        );
      }
      if (!isValidImageBytes(bytes)) {
        throw const _AIRequestException(
          'The selected image bytes are not a valid PNG, JPEG, or WebP image.',
        );
      }
      return _VideoImageSource(
        bytes: bytes,
        mimeType: comma >= 0 && raw.startsWith('data:')
            ? raw.substring(5, raw.indexOf(';')).trim()
            : 'image/png',
      );
    }
    final sourceUrl = params?.sourceImageUrl?.trim();
    if (sourceUrl == null || sourceUrl.isEmpty) return null;
    final client = _injectedClient ?? http.Client();
    try {
      final uri = Uri.tryParse(sourceUrl);
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        return null;
      }
      await ensurePublicDestination(uri);
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers['Accept'] = 'image/*';
      final streamed = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) return null;
      final bytes = await _readBoundedBytes(
        streamed.stream,
        8 * 1024 * 1024,
      ).timeout(const Duration(seconds: 30));
      final contentType = streamed.headers['content-type']
          ?.split(';')
          .first
          .trim();
      if (contentType == null || !contentType.startsWith('image/')) return null;
      if (!isValidImageBytes(bytes)) {
        throw const _AIRequestException(
          'The selected image bytes are not a valid PNG, JPEG, or WebP image.',
        );
      }
      return _VideoImageSource(bytes: bytes, mimeType: contentType);
    } on _AIRequestException {
      rethrow;
    } on LinkUrlValidationException {
      throw const _AIRequestException(
        'The selected image URL is not safe to fetch.',
      );
    } catch (_) {
      return null;
    } finally {
      if (_injectedClient == null) client.close();
    }
  }

  Future<Uint8List> _readBoundedBytes(
    Stream<List<int>> stream,
    int maxBytes,
  ) async {
    final bytes = <int>[];
    await for (final chunk in stream) {
      if (bytes.length + chunk.length > maxBytes) {
        throw const _AIRequestException('The selected image is too large.');
      }
      bytes.addAll(chunk);
    }
    return Uint8List.fromList(bytes);
  }

  Future<AIJob> _executeRemoteAIJob(
    AIJob job,
    List<CanvasNode> currentNodes,
  ) async {
    final client = _injectedClient ?? http.Client();
    try {
      final baseUrl = _effectiveBaseUrl();
      switch (job.capability) {
        case AICapability.textToImage:
          return await _handleRemoteGeneration(client, baseUrl, job);
        case AICapability.sketchToImage:
        case AICapability.imageToImage:
        case AICapability.referenceToImage:
          return await _handleRemoteImageEdit(client, baseUrl, job);
        case AICapability.inpainting:
        case AICapability.outpainting:
        case AICapability.replaceObject:
        case AICapability.removeObject:
        case AICapability.addObject:
        case AICapability.backgroundReplace:
        case AICapability.styleTransfer:
        case AICapability.materialTransfer:
        case AICapability.relighting:
        case AICapability.recolor:
        case AICapability.restyle:
          return await _handleRemoteImageEdit(client, baseUrl, job);
        case AICapability.understandCanvas:
        case AICapability.understandSelection:
        case AICapability.callTools:
        case AICapability.agentGenerate:
        case AICapability.agentEdit:
        case AICapability.agentArrange:
        case AICapability.summarizeNotes:
        case AICapability.promptToDiagram:
          return await _handleRemoteChat(client, baseUrl, job, currentNodes);
        case AICapability.populate:
        case AICapability.compositionRemove:
        case AICapability.rearrange:
        case AICapability.expandScene:
        case AICapability.smartCutout:
          return await _handleRemoteChat(client, baseUrl, job, currentNodes);
        case AICapability.imageToVideo:
          return _handleRemoteVideo(job);
        case AICapability.videoFromImage:
        case AICapability.firstLastFrame:
        case AICapability.cameraMotion:
        case AICapability.animateObject:
        case AICapability.videoRestyle:
          return _failed(
            job,
            'Only imageToVideo is supported by the configured video provider.',
          );
        case AICapability.upscale:
        case AICapability.denoise:
        case AICapability.sharpen:
        case AICapability.restore:
        case AICapability.detailEnhancement:
          return _failed(
            job,
            'The configured OpenAI-compatible endpoint does not expose '
            '${job.capability.name} as a synchronous operation.',
          );
      }
    } finally {
      if (_injectedClient == null) client.close();
    }
  }

  Future<AIJob> _handleRemoteGeneration(
    http.Client client,
    String baseUrl,
    AIJob job,
  ) async {
    final params = job.creativeParams;
    final stylePrompt = params?.stylePreset == null
        ? ''
        : ' [Style: ${params!.stylePreset}]';
    final fullPrompt = '${job.prompt}$stylePrompt';
    final asset = await _generateImage(client, baseUrl, fullPrompt);
    return job.copyWith(
      status: AIJobStatus.completed,
      isSimulated: false,
      resultAssetUrl: asset,
      resultImageUrls: [asset],
      resultText: 'Generated asset via the configured AI endpoint.',
      updatedAt: DateTime.now(),
    );
  }

  Future<String> _generateImage(
    http.Client client,
    String baseUrl,
    String prompt,
  ) {
    final model = _config.openAiImageModel.trim();
    switch (_config.imageApiMode) {
      case ImageApiMode.responses:
        return _handleResponsesImageGeneration(client, baseUrl, prompt, model);
      case ImageApiMode.chatCompletions:
        return _handleChatImageGeneration(client, baseUrl, prompt, model);
      case ImageApiMode.imagesGenerations:
        return _handleImagesApiGeneration(client, baseUrl, prompt, model);
      case ImageApiMode.auto:
        return _generateImageAutomatically(client, baseUrl, prompt, model);
    }
  }

  Future<String> _generateImageAutomatically(
    http.Client client,
    String baseUrl,
    String prompt,
    String model,
  ) async {
    final attempts = <Future<String> Function()>[
      () => _handleResponsesImageGeneration(client, baseUrl, prompt, model),
      () => _handleChatImageGeneration(client, baseUrl, prompt, model),
      () => _handleImagesApiGeneration(client, baseUrl, prompt, model),
    ];
    _AIRequestException? lastUnsupported;
    for (final attempt in attempts) {
      try {
        return await attempt();
      } on _AIRequestException catch (error) {
        if (!_isUnsupportedImageRoute(error)) rethrow;
        lastUnsupported = error;
      }
    }
    throw lastUnsupported ??
        const _AIRequestException('No image generation route succeeded.');
  }

  bool _isUnsupportedImageRoute(_AIRequestException error) {
    final message = error.message.toLowerCase();
    if (message.contains('http 404') ||
        message.contains('http 405') ||
        message.contains('http 415') ||
        message.contains('not implemented') ||
        message.contains('unknown route') ||
        message.contains('route not found')) {
      return true;
    }
    final routeMentioned =
        message.contains('/images/generations') ||
        message.contains('/chat/completions') ||
        message.contains('/responses') ||
        message.contains('image endpoint') ||
        message.contains('image route');
    return routeMentioned &&
            (message.contains('not supported') ||
                message.contains('unsupported') ||
                message.contains('does not support')) ||
        message.contains('does not support image generation') ||
        message.contains('not support image generation') ||
        message.contains('image generation is not supported') ||
        message.contains('did not contain an image asset') ||
        message.contains('did not contain data') ||
        message.contains('chat output') ||
        message.contains('use chat') ||
        message.contains('image generation route');
  }

  String _effectiveBaseUrl() {
    final baseUrl = BackendConfig.normalizeOpenAiBaseUrl(_config.openAiBaseUrl);
    if (!_isWeb) return baseUrl;
    final uri = Uri.tryParse(baseUrl);
    if (uri == null || uri.host.toLowerCase() != 'localhost') return baseUrl;
    return uri.replace(host: '127.0.0.1').toString();
  }

  Future<String> _handleResponsesImageGeneration(
    http.Client client,
    String baseUrl,
    String prompt,
    String model,
  ) async {
    final response = await client
        .post(
          Uri.parse('$baseUrl/responses'),
          headers: _headers(json: true),
          body: jsonEncode({
            'model': model,
            'input': prompt,
            'tools': [
              {'type': 'image_generation'},
            ],
          }),
        )
        .timeout(const Duration(seconds: 120));
    _throwIfNotSuccess(response, 'Responses image generation');
    return _extractResponsesImageAsset(response.body);
  }

  Future<String> _handleImagesApiGeneration(
    http.Client client,
    String baseUrl,
    String prompt,
    String model,
  ) async {
    final response = await client
        .post(
          Uri.parse('$baseUrl/images/generations'),
          headers: _headers(json: true),
          body: jsonEncode({
            'prompt': prompt,
            'model': model,
            'n': 1,
            'size': '1024x1024',
          }),
        )
        .timeout(const Duration(seconds: 90));

    return _extractSuccessfulImageAsset(response, 'Image generation');
  }

  Future<String> _handleChatImageGeneration(
    http.Client client,
    String baseUrl,
    String prompt,
    String model,
  ) async {
    final response = await client
        .post(
          Uri.parse('$baseUrl/chat/completions'),
          headers: _headers(json: true),
          body: jsonEncode({
            'model': model,
            'messages': [
              {'role': 'user', 'content': prompt},
            ],
            'modalities': ['text', 'image'],
          }),
        )
        .timeout(const Duration(seconds: 120));
    _throwIfNotSuccess(response, 'Chat image generation');
    return _extractChatImageAsset(response.body);
  }

  static String _extractSuccessfulImageAsset(
    http.Response response,
    String operation,
  ) {
    _throwIfNotSuccess(response, operation);
    return _extractImageAsset(response.body);
  }

  static String _extractChatImageAsset(String body) {
    final decoded = _decodeMap(body, 'chat image response');
    final choices = decoded['choices'];
    if (choices is List) {
      for (final choice in choices) {
        if (choice is! Map) continue;
        final message = choice['message'];
        if (message is Map) {
          final asset = _findImageAsset(message['images']);
          if (asset != null) return asset;
          final contentAsset = _findImageAsset(message['content']);
          if (contentAsset != null) return contentAsset;
        }
        final choiceAsset = _findImageAsset(choice['images']);
        if (choiceAsset != null) return choiceAsset;
      }
    }

    final asset =
        _findImageAsset(decoded['images']) ??
        _findImageAsset(decoded['data']) ??
        _findImageAsset(decoded['output']);
    if (asset != null) return asset;
    throw const _AIRequestException(
      'Chat image response did not contain an image asset.',
    );
  }

  static String? _findImageAsset(dynamic value) {
    if (value is String) {
      final text = value.trim();
      if (text.startsWith('data:image/')) return text;
      if (text.startsWith('http://') || text.startsWith('https://')) {
        return text;
      }
      final markdown = RegExp(
        r'!\[[^\]]*\]\((data:image/[^)\s]+|https?://[^)\s]+)\)',
      ).firstMatch(text)?.group(1);
      if (markdown != null) return markdown;
      return null;
    }
    if (value is List) {
      for (final item in value) {
        final asset = _findImageAsset(item);
        if (asset != null) return asset;
      }
      return null;
    }
    if (value is! Map) return null;

    final inlineData = value['data']?.toString().trim();
    final inlineMime =
        value['mime_type']?.toString().trim() ??
        value['mimeType']?.toString().trim();
    if (inlineData != null &&
        inlineData.isNotEmpty &&
        inlineMime != null &&
        inlineMime.startsWith('image/')) {
      return 'data:$inlineMime;base64,$inlineData';
    }

    for (final key in const [
      'url',
      'image_url',
      'image',
      'source',
      'inline_data',
      'inlineData',
      'b64_json',
      'base64',
      'data',
      'result',
    ]) {
      final asset = _findImageAsset(value[key]);
      if (asset != null) return asset;
    }

    final base64 =
        value['b64_json']?.toString().trim() ??
        value['base64']?.toString().trim();
    if (base64 != null && base64.isNotEmpty) {
      final mime =
          value['mime_type']?.toString().trim() ??
          value['mimeType']?.toString().trim() ??
          'image/png';
      return 'data:$mime;base64,$base64';
    }
    return null;
  }

  Future<AIJob> _handleRemoteImageEdit(
    http.Client client,
    String baseUrl,
    AIJob job,
  ) async {
    final params = job.creativeParams;
    final source = await _resolveImageBytes(
      client,
      params?.sourceImageBase64,
      params?.sourceImageUrl,
    );
    if (source == null || source.isEmpty) {
      return _failed(
        job,
        'Select an image node with a readable image source before running '
        '${job.capability.name}.',
      );
    }

    if (_isWeb) {
      return _handleWebImageEdit(client, baseUrl, job, source);
    }

    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/images/edits'),
    );
    request.headers.addAll(_headers());
    request.fields.addAll({
      'model': _config.openAiImageModel.trim(),
      'prompt': job.prompt,
      'n': '1',
      'size': '1024x1024',
    });
    request.files.add(
      http.MultipartFile.fromBytes('image', source, filename: 'source.png'),
    );

    final mask = await _resolveImageBytes(
      client,
      params?.maskImageBase64,
      null,
    );
    if (mask != null && mask.isNotEmpty) {
      request.files.add(
        http.MultipartFile.fromBytes('mask', mask, filename: 'mask.png'),
      );
    }

    final response = await _sendMultipart(client, request);
    final String asset;
    if (response.statusCode >= 200 && response.statusCode < 300) {
      asset = _extractImageAsset(response.body);
    } else if (_canUseResponsesImageFallback(response)) {
      asset = await _handleResponsesImageEdit(client, baseUrl, job, source);
    } else {
      _throwIfNotSuccess(response, 'Image edit');
      throw StateError('Unreachable image edit response.');
    }
    return job.copyWith(
      status: AIJobStatus.completed,
      isSimulated: false,
      resultAssetUrl: asset,
      resultImageUrls: [asset],
      resultText:
          '${job.capability.name} completed by the configured endpoint.',
      updatedAt: DateTime.now(),
    );
  }

  Future<AIJob> _handleWebImageEdit(
    http.Client client,
    String baseUrl,
    AIJob job,
    Uint8List source,
  ) async {
    final asset = await _handleResponsesImageEdit(client, baseUrl, job, source);
    return job.copyWith(
      status: AIJobStatus.completed,
      isSimulated: false,
      resultAssetUrl: asset,
      resultImageUrls: [asset],
      resultText:
          '${job.capability.name} completed by the configured endpoint.',
      updatedAt: DateTime.now(),
    );
  }

  bool _canUseResponsesImageFallback(http.Response response) {
    if (response.statusCode == 404 ||
        response.statusCode == 405 ||
        response.statusCode == 415) {
      return true;
    }
    final body = response.body.trimLeft().toLowerCase();
    return response.statusCode >= 500 &&
        (body == 'internal server error' ||
            body.startsWith('<!doctype html') ||
            body.startsWith('<html'));
  }

  Future<String> _handleResponsesImageEdit(
    http.Client client,
    String baseUrl,
    AIJob job,
    Uint8List source,
  ) async {
    final sourceData = 'data:image/png;base64,${base64Encode(source)}';
    final response = await client
        .post(
          Uri.parse('$baseUrl/responses'),
          headers: _headers(json: true),
          body: jsonEncode({
            'model': _config.openAiModel.trim(),
            'input': [
              {
                'role': 'user',
                'content': [
                  {'type': 'input_text', 'text': job.prompt},
                  {'type': 'input_image', 'image_url': sourceData},
                ],
              },
            ],
            'tools': [
              {'type': 'image_generation'},
            ],
            'max_output_tokens': 100,
          }),
        )
        .timeout(const Duration(seconds: 120));
    _throwIfNotSuccess(response, 'Responses image edit');
    return _extractResponsesImageAsset(response.body);
  }

  static String _extractResponsesImageAsset(String body) {
    final decoded = _decodeMap(body, 'Responses image response');
    final output = decoded['output'];
    if (output is List) {
      for (final item in output.whereType<Map>()) {
        if (item['type'] != 'image_generation_call') continue;
        final result = item['result']?.toString().trim();
        if (result != null && result.isNotEmpty) {
          return result.startsWith('data:')
              ? result
              : 'data:image/png;base64,$result';
        }
      }
    }
    throw const _AIRequestException(
      'Responses image response did not contain an image asset.',
    );
  }

  Future<AIJob> _handleRemoteChat(
    http.Client client,
    String baseUrl,
    AIJob job,
    List<CanvasNode> currentNodes,
  ) async {
    final nodeSummary = currentNodes
        .map(
          (node) =>
              '${node.name ?? node.id} (${node.type.name} at '
              '(${node.x.toInt()}, ${node.y.toInt()}))',
        )
        .join(', ');
    final response = await client
        .post(
          Uri.parse('$baseUrl/chat/completions'),
          headers: _headers(json: true),
          body: jsonEncode({
            'model': _config.openAiModel.trim(),
            'messages': [
              {
                'role': 'system',
                'content':
                    'You are a Creative Canvas assistant. Return a concise '
                    'and actionable response for the requested operation.',
              },
              {
                'role': 'user',
                'content':
                    'Canvas nodes: [$nodeSummary]. Request: ${job.prompt}',
              },
            ],
            'max_tokens': 500,
          }),
        )
        .timeout(const Duration(seconds: 90));
    _throwIfNotSuccess(response, 'Chat completion');
    final text = _extractChatText(response.body);
    return job.copyWith(
      status: AIJobStatus.completed,
      isSimulated: false,
      resultText: text,
      proposedActions: job.capability == AICapability.agentArrange
          ? [
              const AIAssistantAction(
                actionType: 'agentArrange',
                payload: {'align': 'smart_grid'},
                description: 'Arrange canvas nodes using the assistant result.',
              ),
            ]
          : const [],
      updatedAt: DateTime.now(),
    );
  }

  Map<String, String> _headers({bool json = false}) {
    final headers = <String, String>{
      'Authorization': 'Bearer ${_config.openAiApiKey.trim()}',
    };
    if (json) headers['Content-Type'] = 'application/json';
    return headers;
  }

  Future<http.Response> _sendMultipart(
    http.Client client,
    http.MultipartRequest request,
  ) async {
    final streamed = await client
        .send(request)
        .timeout(const Duration(seconds: 90));
    return http.Response.fromStream(streamed);
  }

  static void _throwIfNotSuccess(http.Response response, String operation) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    throw _AIRequestException(
      '$operation failed with HTTP ${response.statusCode}: '
      '${_responseError(response.body)}',
    );
  }

  static String _responseError(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return 'empty response';
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final error = decoded['error'];
        if (error is Map && error['message'] != null) {
          return error['message'].toString();
        }
        if (error != null) return error.toString();
        if (decoded['message'] != null) return decoded['message'].toString();
      }
    } catch (_) {}
    return trimmed.length > 500 ? '${trimmed.substring(0, 500)}…' : trimmed;
  }

  static String _extractImageAsset(String body) {
    final decoded = _decodeMap(body, 'image response');
    final data = decoded['data'];
    if (data is! List || data.isEmpty || data.first is! Map) {
      throw const _AIRequestException('Image response did not contain data.');
    }
    final item = data.first as Map;
    final url = item['url']?.toString().trim();
    if (url != null && url.isNotEmpty) return url;
    final base64 = item['b64_json']?.toString().trim();
    if (base64 != null && base64.isNotEmpty) {
      return base64.startsWith('data:')
          ? base64
          : 'data:image/png;base64,$base64';
    }
    throw const _AIRequestException(
      'Image response did not contain a URL or b64_json asset.',
    );
  }

  static String _extractChatText(String body) {
    final decoded = _decodeMap(body, 'chat response');
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) {
      throw const _AIRequestException('Chat response did not contain choices.');
    }
    final message = (choices.first as Map)['message'];
    if (message is! Map) {
      throw const _AIRequestException(
        'Chat response did not contain a message.',
      );
    }
    final content = message['content'];
    if (content is String && content.trim().isNotEmpty) return content.trim();
    if (content is List) {
      final parts = content
          .whereType<Map>()
          .map((part) => part['text']?.toString() ?? '')
          .where((text) => text.trim().isNotEmpty)
          .join('\n')
          .trim();
      if (parts.isNotEmpty) return parts;
    }
    throw const _AIRequestException('Chat response contained no text.');
  }

  static Map<String, dynamic> _decodeMap(String body, String operation) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    throw _AIRequestException('Invalid JSON in $operation.');
  }

  Future<Uint8List?> _resolveImageBytes(
    http.Client client,
    String? base64Value,
    String? sourceUrl,
  ) async {
    final base64 = base64Value?.trim();
    if (base64 != null && base64.isNotEmpty) {
      final comma = base64.indexOf(',');
      final encoded = comma >= 0 ? base64.substring(comma + 1) : base64;
      try {
        return Uint8List.fromList(base64Decode(encoded));
      } catch (_) {
        throw const _AIRequestException(
          'The selected image base64 is invalid.',
        );
      }
    }

    final url = sourceUrl?.trim();
    if (url == null || url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw const _AIRequestException(
        'The selected image is local-only; provide an image data source first.',
      );
    }
    final response = await client
        .get(
          uri,
          headers: const {
            'Accept': 'image/*',
            'User-Agent': 'Varian/1.0 image-source',
          },
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _AIRequestException(
        'Could not download the selected image (HTTP ${response.statusCode}).',
      );
    }
    if (response.bodyBytes.isEmpty) {
      throw const _AIRequestException('The selected image response was empty.');
    }
    if (!isValidImageBytes(response.bodyBytes)) {
      throw const _AIRequestException(
        'The selected image bytes are not a valid PNG, JPEG, or WebP image.',
      );
    }
    final contentType = response.headers['content-type']?.toLowerCase();
    if (contentType != null &&
        contentType.isNotEmpty &&
        !contentType.startsWith('image/')) {
      throw const _AIRequestException(
        'The selected image URL did not return an image.',
      );
    }
    return response.bodyBytes;
  }

  AIJob _failed(AIJob job, String message) => job.copyWith(
    status: AIJobStatus.failed,
    isSimulated: false,
    errorMessage: message,
    updatedAt: DateTime.now(),
  );

  static String _errorText(Object error) {
    if (error is _AIRequestException) return error.message;
    if (error is TimeoutException) {
      return 'AI endpoint timed out. Verify the server is reachable and try again.';
    }
    if (error is http.ClientException) {
      return 'Browser could not reach the AI endpoint. Verify CORS, OPTIONS preflight, HTTPS, and localhost reachability.';
    }
    final text = error.toString().toLowerCase();
    if (text.contains('failed to fetch') ||
        text.contains('xmlhttprequest') ||
        text.contains('clientfailedtofetch')) {
      return 'Browser could not reach the AI endpoint. Verify CORS, OPTIONS preflight, HTTPS, and localhost reachability.';
    }
    return 'AI request failed. Check the configured endpoint and try again.';
  }

  Future<AIJob> _executeSimulatedRemoteJob(
    AIJob job,
    List<CanvasNode> currentNodes,
  ) async {
    await Future.delayed(const Duration(milliseconds: 250));

    if (job.capability == AICapability.summarizeNotes) {
      final notes = currentNodes
          .where((node) => node.type == NodeType.stickyNote)
          .map((node) => (node.payload as StickyNotePayload).text.trim())
          .where((text) => text.isNotEmpty)
          .toList();
      return job.copyWith(
        status: AIJobStatus.completed,
        isSimulated: true,
        resultText: notes.isEmpty
            ? 'No sticky notes found on the canvas.'
            : notes.join('\n'),
        updatedAt: DateTime.now(),
      );
    }

    switch (job.category) {
      case AICreativeCategory.generation:
        return job.copyWith(
          status: AIJobStatus.completed,
          isSimulated: true,
          resultAssetUrl:
              'https://images.unsplash.com/photo-1600585154340-be6161a56a0c?auto=format&fit=crop&w=1200&q=80',
          resultImageUrls: const [
            'https://images.unsplash.com/photo-1600585154340-be6161a56a0c?auto=format&fit=crop&w=1200&q=80',
            'https://images.unsplash.com/photo-1512917774080-9991f1c4c750?auto=format&fit=crop&w=1200&q=80',
          ],
          resultText:
              'Simulated preview for "${job.prompt}". Configure a remote AI provider for live results.',
          updatedAt: DateTime.now(),
        );
      case AICreativeCategory.generativeEditing:
      case AICreativeCategory.visualTransformation:
      case AICreativeCategory.enhancement:
      case AICreativeCategory.compositionAI:
      case AICreativeCategory.videoAI:
      case AICreativeCategory.aiAssistant:
        return job.copyWith(
          status: AIJobStatus.completed,
          isSimulated: true,
          resultText:
              'Simulated preview for ${job.capability.name}. Configure a remote AI provider for live results.',
          updatedAt: DateTime.now(),
        );
    }
  }

  static (List<CanvasNode>, List<CanvasEdge>) buildGeneratedDiagram(
    String title,
    Offset origin,
  ) {
    final input = CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.rectangle,
      x: origin.dx,
      y: origin.dy,
      width: 180,
      height: 80,
      name: '$title Input',
      payload: ShapePayload(),
    );
    final decision = CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.diamond,
      x: origin.dx + 260,
      y: origin.dy,
      width: 140,
      height: 100,
      name: '$title Decision',
      payload: ShapePayload(),
    );
    final output = CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.rectangle,
      x: origin.dx + 500,
      y: origin.dy,
      width: 180,
      height: 80,
      name: '$title Output',
      payload: ShapePayload(),
    );
    return (
      [input, decision, output],
      [
        CanvasEdge(
          id: const Uuid().v4(),
          sourceNodeId: input.id,
          targetNodeId: decision.id,
        ),
        CanvasEdge(
          id: const Uuid().v4(),
          sourceNodeId: decision.id,
          targetNodeId: output.id,
        ),
      ],
    );
  }

  CanvasNode spawnImageNodeFromJob(
    AIJob job, {
    Offset? position,
    String? variantOfNodeId,
  }) {
    final pos = position ?? const Offset(200, 200);
    final url =
        job.resultAssetUrl ??
        (job.resultImageUrls.isNotEmpty ? job.resultImageUrls.first : '');

    return CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.image,
      x: pos.dx,
      y: pos.dy,
      width: 480,
      height: 360,
      name: 'AI: ${job.prompt.isNotEmpty ? job.prompt : job.capability.name}',
      variantOfNodeId: variantOfNodeId,
      payload: ImagePayload(url: url),
    );
  }

  CanvasNode spawnVideoNodeFromJob(
    AIJob job, {
    Offset? position,
    String? variantOfNodeId,
  }) {
    final pos = position ?? const Offset(220, 220);
    final path = _isWeb ? null : job.resultVideoPath?.trim();
    final webUrl = job.resultVideoUrl?.trim();
    final remoteUrl = job.resultAssetUrl?.trim();
    final validRemoteUrl = remoteUrl == null || remoteUrl.isEmpty
        ? null
        : _validHttpsUrl(remoteUrl)
        ? remoteUrl
        : null;
    if ((path == null || path.isEmpty) &&
        (webUrl == null || webUrl.isEmpty) &&
        validRemoteUrl == null) {
      throw StateError(
        'Cannot create a video node without a valid video artifact.',
      );
    }

    return CanvasNode(
      id: const Uuid().v4(),
      type: NodeType.videoCard,
      x: pos.dx,
      y: pos.dy,
      width: 540,
      height: 320,
      name:
          'AI Video: ${job.prompt.isNotEmpty ? job.prompt : job.capability.name}',
      variantOfNodeId: variantOfNodeId,
      payload: VideoPayload(
        title: job.prompt.isNotEmpty ? job.prompt : 'AI Generated Video',
        videoPath: path?.isNotEmpty == true ? path : null,
        videoArtifactReference: job.resultVideoReference,
        videoUrl: path?.isNotEmpty == true
            ? null
            : (webUrl?.isNotEmpty == true ? webUrl : validRemoteUrl),
        isPlaying: true,
        isTemporary: false,
      ),
    );
  }

  static bool _validHttpsUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }
}

class _VideoImageSource {
  final Uint8List bytes;
  final String mimeType;

  const _VideoImageSource({required this.bytes, required this.mimeType});
}

class _AIRequestException implements Exception {
  final String message;

  const _AIRequestException(this.message);

  @override
  String toString() => message;
}
