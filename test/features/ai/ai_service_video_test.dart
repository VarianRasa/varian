import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/features/ai/data/ai_service.dart';
import 'package:varian/features/ai/data/video_artifact_store.dart';
import 'package:varian/features/ai/data/video_provider.dart';

const _minimalPngBytes = <int>[137, 80, 78, 71, 13, 10, 26, 10];

Uint8List _minimalMp4() => Uint8List.fromList([
  0,
  0,
  0,
  16,
  102,
  116,
  121,
  112,
  105,
  115,
  111,
  109,
  0,
  0,
  0,
  0,
]);

AIJob _videoJob({AICreativeParams? creativeParams}) {
  final now = DateTime(2026, 8, 24);
  return AIJob(
    id: 'video-job',
    projectId: 'project',
    capability: AICapability.imageToVideo,
    prompt: 'animate the facade',
    creativeParams: creativeParams,
    status: AIJobStatus.processing,
    createdAt: now,
    updatedAt: now,
  );
}

String _testVideoKey() =>
    String.fromCharCodes(const [118, 105, 100, 101, 111, 45, 107, 101, 121]);

BackendConfig _videoConfig({String? baseUrl}) => BackendConfig(
  videoApiKey: _testVideoKey(),
  videoApiBaseUrl: baseUrl ?? '',
  videoModel: 'video-model',
);

class _FakeVideoProvider implements VideoProviderClient {
  final List<VideoProviderJob> polls;
  final Uint8List content;
  int pollCount = 0;
  int createCount = 0;

  _FakeVideoProvider({required this.polls, required this.content});

  @override
  Future<VideoProviderJob> createImageToVideo({
    required Uint8List imageBytes,
    required String imageMimeType,
    required String prompt,
    required String duration,
    required String aspectRatio,
  }) async {
    createCount++;
    expect(imageBytes, _minimalPng());
    expect(imageMimeType, 'image/png');
    expect(prompt, 'animate the facade');
    expect(duration, '4');
    expect(aspectRatio, '16:9');
    return const VideoProviderJob(requestId: 'v1', status: 'queued');
  }

  @override
  Future<VideoProviderJob> poll(String requestId) async {
    final index = pollCount < polls.length ? pollCount : polls.length - 1;
    pollCount++;
    return polls[index];
  }

  @override
  Future<Uint8List> downloadContent(String requestId) async => content;

  @override
  Future<(bool, String?)> testConnection() async => (true, null);
}

Uint8List _minimalPng() => Uint8List.fromList(_minimalPngBytes);

void main() {
  test('polls direct provider and stores the completed MP4 artifact', () async {
    final provider = _FakeVideoProvider(
      polls: const [VideoProviderJob(requestId: 'v1', status: 'completed')],
      content: _minimalMp4(),
    );
    final store = MemoryVideoArtifactStore();

    final result =
        await AIService(
          _videoConfig(baseUrl: 'https://provider.test/v1'),
          null,
          false,
          provider,
          store,
          (_) async {},
        ).executeJob(
          _videoJob(
            creativeParams: AICreativeParams(
              sourceImageBase64: base64Encode(_minimalPngBytes),
            ),
          ),
          const [],
        );

    expect(result.status, AIJobStatus.completed);
    expect(result.isSimulated, isFalse);
    expect(result.resultAssetUrl, isNull);
    expect(result.resultVideoPath, startsWith('memory://'));
    expect(provider.pollCount, 1);
  });

  test('rejects decoded non-image base64 before provider submission', () async {
    final provider = _FakeVideoProvider(
      polls: const [VideoProviderJob(requestId: 'v1', status: 'completed')],
      content: _minimalMp4(),
    );

    final result =
        await AIService(
          _videoConfig(),
          null,
          false,
          provider,
          MemoryVideoArtifactStore(),
          (_) async {},
        ).executeJob(
          _videoJob(
            creativeParams: AICreativeParams(
              sourceImageBase64: base64Encode(const [1, 2, 3]),
            ),
          ),
          const [],
        );

    expect(result.status, AIJobStatus.failed);
    expect(
      result.errorMessage,
      'The selected image bytes are not a valid PNG, JPEG, or WebP image.',
    );
    expect(provider.createCount, 0);
  });

  test('rejects malformed base64 before provider submission', () async {
    final provider = _FakeVideoProvider(
      polls: const [VideoProviderJob(requestId: 'v1', status: 'completed')],
      content: _minimalMp4(),
    );

    final result =
        await AIService(
          _videoConfig(),
          null,
          false,
          provider,
          MemoryVideoArtifactStore(),
          (_) async {},
        ).executeJob(
          _videoJob(
            creativeParams: const AICreativeParams(sourceImageBase64: '%%%'),
          ),
          const [],
        );

    expect(result.status, AIJobStatus.failed);
    expect(result.errorMessage, 'The selected image base64 is invalid.');
    expect(provider.createCount, 0);
  });

  test(
    'rejects invalid downloaded image bytes before provider submission',
    () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        return http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'content-type': 'image/png'},
        );
      });
      addTearDown(client.close);
      final provider = _FakeVideoProvider(
        polls: const [VideoProviderJob(requestId: 'v1', status: 'completed')],
        content: _minimalMp4(),
      );

      final result =
          await AIService(
            _videoConfig(),
            client,
            false,
            provider,
            MemoryVideoArtifactStore(),
            (_) async {},
          ).executeJob(
            _videoJob(
              creativeParams: const AICreativeParams(
                sourceImageUrl: 'https://example.com/image.png',
              ),
            ),
            const [],
          );

      expect(result.status, AIJobStatus.failed);
      expect(
        result.errorMessage,
        'The selected image bytes are not a valid PNG, JPEG, or WebP image.',
      );
      expect(requests, 1);
      expect(provider.createCount, 0);
    },
  );

  test('returns a safe failure when the provider is not configured', () async {
    final provider = _FakeVideoProvider(
      polls: const [
        VideoProviderJob(
          requestId: 'v1',
          status: 'failed',
          errorMessage: 'Provider rejected the source image.',
        ),
      ],
      content: _minimalMp4(),
    );

    final result =
        await AIService(
          _videoConfig(),
          null,
          false,
          provider,
          MemoryVideoArtifactStore(),
          (_) async {},
        ).executeJob(
          _videoJob(
            creativeParams: AICreativeParams(
              sourceImageBase64: base64Encode(_minimalPngBytes),
            ),
          ),
          const [],
        );

    expect(result.status, AIJobStatus.failed);
    expect(result.errorMessage, contains('Provider rejected the source image'));
  });

  test('stops after the bounded polling window', () async {
    final provider = _FakeVideoProvider(
      polls: const [VideoProviderJob(requestId: 'v1', status: 'queued')],
      content: _minimalMp4(),
    );

    final result =
        await AIService(
          _videoConfig(),
          null,
          false,
          provider,
          MemoryVideoArtifactStore(),
          (_) async {},
        ).executeJob(
          _videoJob(
            creativeParams: AICreativeParams(
              sourceImageBase64: base64Encode(_minimalPngBytes),
            ),
          ),
          const [],
        );

    expect(result.status, AIJobStatus.failed);
    expect(result.errorMessage, contains('timed out'));
    expect(provider.pollCount, 150);
  });
}
