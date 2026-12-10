import 'package:flutter_test/flutter_test.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/features/ai/data/agent_cli_provider_binding.dart';
import 'package:varian/features/ai/data/video_provider.dart';

void main() {
  group('Agent CLI provider binding', () {
    test('binds video approvals to the effective OpenAI fallback route', () {
      const config = BackendConfig(
        openAiApiKey: 'local-test-key-one',
        openAiBaseUrl: 'https://video-one.example/v1',
        openAiModel: 'test-chat',
        videoModel: 'test-video',
      );
      const changedKey = BackendConfig(
        openAiApiKey: 'local-test-key-two',
        openAiBaseUrl: 'https://video-one.example/v1',
        openAiModel: 'test-chat',
        videoModel: 'test-video',
      );
      const changedEndpoint = BackendConfig(
        openAiApiKey: 'local-test-key-one',
        openAiBaseUrl: 'https://video-two.example/v1',
        openAiModel: 'test-chat',
        videoModel: 'test-video',
      );

      final binding = resolveAgentCliProviderBinding(
        config,
        'generate_video_from_image',
      );
      final changedKeyBinding = resolveAgentCliProviderBinding(
        changedKey,
        'generate_video_from_image',
      );
      final changedEndpointBinding = resolveAgentCliProviderBinding(
        changedEndpoint,
        'generate_video_from_image',
      );

      expect(binding, isNotNull);
      expect(binding!.provider, 'OpenAI-compatible Videos');
      expect(binding.model, 'test-video');
      expect(
        changedKeyBinding!.settingsFingerprint,
        isNot(binding.settingsFingerprint),
      );
      expect(
        changedEndpointBinding!.settingsFingerprint,
        isNot(binding.settingsFingerprint),
      );
    });

    test('does not report a stale OpenAI model for a Wan Space route', () {
      const config = BackendConfig(
        videoProviderMode: VideoProviderMode.wanGradio,
        videoModel: 'stale-openai-video-model',
        wanHfSpaceUrl: 'https://example-wan.hf.space',
      );

      final binding = resolveAgentCliProviderBinding(
        config,
        'generate_video_from_image',
      );

      expect(binding, isNotNull);
      expect(binding!.provider, 'Hugging Face Spaces');
      expect(binding.model, 'Wan2.1 Space (example-wan.hf.space)');
      expect(binding.model, isNot(contains('stale-openai')));
    });

    test(
      'binds the Wan Space host and token and rejects unsupported routes',
      () {
        const wan = BackendConfig(
          videoProviderMode: VideoProviderMode.wanGradio,
          wanHfSpaceUrl: 'https://example-wan.hf.space',
          wanHfToken: 'fixture-hf-token-one',
        );
        const changedHost = BackendConfig(
          videoProviderMode: VideoProviderMode.wanGradio,
          wanHfSpaceUrl: 'https://another-wan.hf.space',
          wanHfToken: 'fixture-hf-token-one',
        );
        const changedToken = BackendConfig(
          videoProviderMode: VideoProviderMode.wanGradio,
          wanHfSpaceUrl: 'https://example-wan.hf.space',
          wanHfToken: 'fixture-hf-token-two',
        );
        const malformedSpace = BackendConfig(
          videoProviderMode: VideoProviderMode.wanGradio,
          wanHfSpaceUrl: 'https://example.test/space',
        );

        final binding = resolveAgentCliProviderBinding(
          wan,
          'generate_video_from_image',
        );
        final hostBinding = resolveAgentCliProviderBinding(
          changedHost,
          'generate_video_from_image',
        );
        final tokenBinding = resolveAgentCliProviderBinding(
          changedToken,
          'generate_video_from_image',
        );

        expect(binding, isNotNull);
        expect(
          hostBinding!.settingsFingerprint,
          isNot(binding!.settingsFingerprint),
        );
        expect(
          tokenBinding!.settingsFingerprint,
          isNot(binding.settingsFingerprint),
        );
        expect(
          resolveAgentCliProviderBinding(
            malformedSpace,
            'generate_video_from_image',
          ),
          isNull,
        );
        expect(
          resolveAgentCliProviderBinding(
            const BackendConfig(videoProviderMode: VideoProviderMode.ffmpeg),
            'generate_video_from_image',
          ),
          isNull,
        );
        expect(
          resolveAgentCliProviderBinding(
            const BackendConfig(videoProviderMode: VideoProviderMode.invalid),
            'generate_video_from_image',
          ),
          isNull,
        );
      },
    );

    test('discloses and binds the implicit image route for text-to-3D', () {
      const config = BackendConfig(
        openAiApiKey: 'local-test-key',
        openAiBaseUrl: 'https://image.example/v1',
        openAiModel: 'test-chat',
        openAiImageModel: 'test-image',
        threeDEnabled: true,
        threeDProvider: 'triposr',
      );
      const changedImageRoute = BackendConfig(
        openAiApiKey: 'local-test-key',
        openAiBaseUrl: 'https://image-changed.example/v1',
        openAiModel: 'test-chat',
        openAiImageModel: 'test-image',
        threeDEnabled: true,
        threeDProvider: 'triposr',
      );
      const missingOpenAi = BackendConfig(
        threeDEnabled: true,
        threeDProvider: 'triposr',
      );

      final binding = resolveAgentCliProviderBinding(
        config,
        'generate_3d',
        generatesReferenceImage: true,
      );
      final changedBinding = resolveAgentCliProviderBinding(
        changedImageRoute,
        'generate_3d',
        generatesReferenceImage: true,
      );

      expect(binding, isNotNull);
      expect(binding!.provider, 'OpenAI-compatible image + triposr');
      expect(binding.model, 'test-image + triposr');
      expect(
        changedBinding!.settingsFingerprint,
        isNot(binding.settingsFingerprint),
      );
      expect(
        resolveAgentCliProviderBinding(
          missingOpenAi,
          'generate_3d',
          generatesReferenceImage: true,
        ),
        isNull,
      );
    });
  });
}
