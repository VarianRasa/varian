import 'package:flutter_test/flutter_test.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/features/ai/data/video_provider.dart';

String _testKey() => String.fromCharCodes(const [
  103,
  101,
  110,
  101,
  114,
  97,
  108,
  45,
  107,
  101,
  121,
]);

void main() {
  test('video settings fall back to general provider values', () {
    final config = BackendConfig(
      openAiApiKey: _testKey(),
      openAiBaseUrl: 'https://provider.test/v1',
      videoModel: 'video-model',
    );

    expect(config.effectiveVideoApiKey, _testKey());
    expect(config.effectiveVideoBaseUrl, 'https://provider.test/v1');
    expect(config.isVideoConfigured, isTrue);
  });

  test('video mode defaults to OpenAI videos', () {
    expect(
      const BackendConfig().videoProviderMode,
      VideoProviderMode.openAiVideos,
    );
  });

  test('video settings reject an invalid base URL', () {
    final config = BackendConfig(
      videoApiKey: _testKey(),
      videoApiBaseUrl: 'http://provider.test/v1?invalid=1',
      videoModel: 'video-model',
    );

    expect(config.isVideoConfigured, isFalse);
  });

  test('normalizes a valid video base override before saving', () {
    final config = BackendConfig(
      videoApiKey: _testKey(),
      videoApiBaseUrl: 'https://provider.test/v1///',
      videoModel: 'video-model',
    ).normalized();

    expect(config.videoApiBaseUrl, 'https://provider.test/v1');
    expect(config.effectiveVideoBaseUrl, 'https://provider.test/v1');
  });

  test('rejects video base URLs with userinfo when normalized', () {
    expect(
      () => const BackendConfig(
        videoApiBaseUrl: 'https://user@provider.test/v1',
        videoModel: 'video-model',
      ).normalized(),
      throwsA(isA<FormatException>()),
    );
  });

  test('keeps an empty video base as a fallback to the general base', () {
    final config = BackendConfig(
      openAiApiKey: _testKey(),
      openAiBaseUrl: 'https://general.test/v1',
      videoModel: 'video-model',
    );

    expect(config.videoApiBaseUrl, isEmpty);
    expect(config.effectiveVideoBaseUrl, 'https://general.test/v1');
  });
}
