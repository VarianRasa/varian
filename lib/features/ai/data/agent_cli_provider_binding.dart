import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../../data/remote/backend_config.dart';
import 'video_provider.dart';

/// The provider route shown to the terminal and an app-only fingerprint for
/// validating that the route, endpoint, and credentials have not changed.
///
/// [settingsFingerprint] is never serialized into protocol frames or jobs.
final class AgentCliProviderBinding {
  final String provider;
  final String model;
  final String settingsFingerprint;

  const AgentCliProviderBinding({
    required this.provider,
    required this.model,
    required this.settingsFingerprint,
  });
}

AgentCliProviderBinding? resolveAgentCliProviderBinding(
  BackendConfig config,
  String toolName, {
  bool generatesReferenceImage = false,
}) {
  final String provider;
  final String model;
  final List<Object?> settings;

  switch (toolName) {
    case 'generate_image':
    case 'edit_image':
      if (!config.isOpenAiConfigured) return null;
      provider = toolName == 'edit_image'
          ? 'OpenAI-compatible image edit'
          : 'OpenAI-compatible image';
      model = config.openAiImageModel;
      settings = [
        config.openAiApiKey,
        config.openAiBaseUrl,
        config.openAiModel,
        config.openAiImageModel,
        config.imageApiMode.name,
        if (toolName == 'edit_image') config.imageEditApiMode.name,
      ];
    case 'generate_video_from_image':
      if (!config.isVideoConfigured ||
          config.videoProviderMode == VideoProviderMode.ffmpeg ||
          config.videoProviderMode == VideoProviderMode.invalid) {
        return null;
      }
      if (config.videoProviderMode == VideoProviderMode.wanGradio) {
        final space = Uri.tryParse(config.wanHfSpaceUrl.trim());
        if (space == null ||
            space.scheme != 'https' ||
            space.host.isEmpty ||
            space.userInfo.isNotEmpty ||
            space.hasQuery ||
            space.hasFragment ||
            space.port != 443 && space.port != 0 ||
            !space.host.toLowerCase().endsWith('.hf.space')) {
          return null;
        }
        provider = 'Hugging Face Spaces';
        model = 'Wan2.1 Space (${space.host.toLowerCase()})';
      } else {
        provider = config.videoProviderMode == VideoProviderMode.comfyUiBridge
            ? 'ComfyUI bridge'
            : 'OpenAI-compatible Videos';
        model = config.videoModel.trim();
        if (model.isEmpty) return null;
      }
      settings = [
        config.videoProviderMode.name,
        config.videoModel,
        config.videoApiBaseUrl,
        config.videoApiKey,
        if (config.videoProviderMode != VideoProviderMode.ffmpeg) ...[
          config.effectiveVideoBaseUrl,
          config.effectiveVideoApiKey,
        ],
        config.videoBridgeToken,
        config.wanHfSpaceUrl,
        config.wanHfToken,
        config.comfyUiPath,
        config.comfyUiPort,
      ];
    case 'generate_3d':
      if (!config.isThreeDConfigured) return null;
      if (generatesReferenceImage &&
          (!agentCliThreeDProviderNeedsImage(config.threeDProvider) ||
              !config.isOpenAiConfigured)) {
        return null;
      }
      provider = generatesReferenceImage
          ? 'OpenAI-compatible image + ${config.threeDProvider}'
          : config.threeDProvider;
      model = generatesReferenceImage
          ? '${config.openAiImageModel} + ${config.threeDProvider}'
          : config.threeDProvider;
      settings = [
        config.threeDEnabled,
        config.threeDProvider,
        config.threeDBaseUrl,
        config.threeDApiKey,
        if (generatesReferenceImage) ...[
          config.openAiApiKey,
          config.openAiBaseUrl,
          config.openAiModel,
          config.openAiImageModel,
          config.imageApiMode.name,
        ],
      ];
    default:
      return null;
  }

  final fingerprint = sha256
      .convert(utf8.encode(jsonEncode([toolName, ...settings])))
      .toString();
  return AgentCliProviderBinding(
    provider: provider,
    model: model,
    settingsFingerprint: fingerprint,
  );
}

bool agentCliThreeDProviderNeedsImage(String provider) => const {
  'triposr',
  'trellis',
  'fal-trellis2',
  'hunyuan3d',
}.contains(provider.trim().toLowerCase());
