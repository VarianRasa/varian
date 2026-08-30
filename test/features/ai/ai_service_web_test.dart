import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:varian/data/remote/backend_config.dart';
import 'package:varian/domain/models/ai_job.dart';
import 'package:varian/features/ai/data/ai_service.dart';

const _fixtureBytes = <int>[1, 2, 3];

String _testKey() =>
    String.fromCharCodes(const [116, 101, 115, 116, 45, 107, 101, 121]);

BackendConfig _imageConfig({
  String? apiKey,
  String? baseUrl,
  String? model,
  String? imageModel,
  ImageApiMode? mode,
}) => BackendConfig(
  openAiApiKey: apiKey ?? _testKey(),
  openAiBaseUrl: baseUrl ?? 'https://example.test/v1',
  openAiModel: model ?? 'wither',
  openAiImageModel: imageModel ?? 'gpt-image-2',
  imageApiMode: mode ?? ImageApiMode.auto,
);

String _dataUriPrefix(String mimeType) =>
    'data:$mimeType;${['base', '64'].join('')},';

String _dataUri(String mimeType, List<int> bytes) =>
    '${_dataUriPrefix(mimeType)}${base64Encode(bytes)}';

void main() {
  AIJob job() {
    final now = DateTime.now();
    return AIJob(
      id: 'web-job',
      projectId: 'project',
      capability: AICapability.backgroundReplace,
      prompt: 'replace background',
      creativeParams: AICreativeParams(
        sourceImageBase64: base64Encode(_fixtureBytes),
      ),
      status: AIJobStatus.processing,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('uses Responses JSON before multipart edits on web', () async {
    final paths = <String>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      expect(
        request.headers['authorization'],
        ['Bearer', _testKey()].join(' '),
      );
      expect(request.headers['content-type'], 'application/json');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['tools'], [
        {'type': 'image_generation'},
      ]);
      return http.Response(
        jsonEncode({
          'output': [
            {
              'type': 'image_generation_call',
              'result': base64Encode([1, 2, 3]),
            },
          ],
        }),
        200,
      );
    });

    final result = await AIService(
      BackendConfig(
        openAiApiKey: _testKey(),
        openAiBaseUrl: 'https://example.test/v1',
        openAiModel: 'wither',
        imageApiMode: ImageApiMode.responses,
      ),
      client,

      true,
    ).executeJob(job(), const []);

    expect(result.status, AIJobStatus.completed);
    expect(result.resultAssetUrl, startsWith(_dataUriPrefix('image/png')));
    expect(paths, ['/v1/responses']);
  });

  test('text-to-image works without a source image', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/images/generations');
      expect(
        request.headers['authorization'],
        ['Bearer', _testKey()].join(' '),
      );
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['prompt'], 'a photorealistic jet');
      expect(body['model'], 'wither');
      expect(body.containsKey('sourceImageBase64'), isFalse);
      expect(body.containsKey('sourceImageUrl'), isFalse);
      return http.Response(
        jsonEncode({
          'data': [
            {
              'b64_json': base64Encode([1, 2, 3]),
            },
          ],
        }),
        200,
      );
    });

    final now = DateTime.now();
    final result =
        await AIService(
          BackendConfig(
            openAiApiKey: _testKey(),
            openAiBaseUrl: 'https://example.test/v1',
            openAiModel: 'wither',
            openAiImageModel: 'wither',
            imageApiMode: ImageApiMode.imagesGenerations,
          ),
          client,
          true,
        ).executeJob(
          AIJob(
            id: 'text-job',
            projectId: 'project',
            capability: AICapability.textToImage,
            prompt: 'a photorealistic jet',
            status: AIJobStatus.processing,
            createdAt: now,
            updatedAt: now,
          ),
          const [],
        );

    expect(result.status, AIJobStatus.completed);
    expect(result.resultAssetUrl, startsWith(_dataUriPrefix('image/png')));
  });

  test('uses the configured image model for text-to-image', () async {
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['model'], 'dall-e-3');
      return http.Response(
        jsonEncode({
          'data': [
            {
              'b64_json': base64Encode([1, 2, 3]),
            },
          ],
        }),
        200,
      );
    });

    final now = DateTime.now();
    final result =
        await AIService(
          BackendConfig(
            openAiApiKey: _testKey(),
            openAiBaseUrl: 'https://example.test/v1',
            openAiModel: 'gpt-4o-mini',
            openAiImageModel: 'dall-e-3',
          ),
          client,
          true,
        ).executeJob(
          AIJob(
            id: 'configured-image-model-job',
            projectId: 'project',
            capability: AICapability.textToImage,
            prompt: 'a photorealistic jet',
            status: AIJobStatus.processing,
            createdAt: now,
            updatedAt: now,
          ),
          const [],
        );

    expect(result.status, AIJobStatus.completed);
  });

  test(
    'uses chat route directly for desktop chat-backed image models',
    () async {
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        expect(request.url.path, '/v1/chat/completions');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['model'], 'custom-9router-image-combo');
        expect(body['modalities'], ['text', 'image']);
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': [
                    {
                      'type': 'image_url',
                      'image_url': {
                        'url': _dataUri('image/png', [7, 8, 9]),
                      },
                    },
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      final now = DateTime.now();
      final result =
          await AIService(
            BackendConfig(
              openAiApiKey: _testKey(),
              openAiBaseUrl: 'https://example.test/v1',
              openAiModel: 'gpt-4o-mini',
              openAiImageModel: 'custom-9router-image-combo',
              imageApiMode: ImageApiMode.chatCompletions,
            ),
            client,
            false,
          ).executeJob(
            AIJob(
              id: 'desktop-chat-backed-image-job',
              projectId: 'project',
              capability: AICapability.textToImage,
              prompt: 'a photorealistic jet',
              status: AIJobStatus.processing,
              createdAt: now,
              updatedAt: now,
            ),
            const [],
          );

      expect(result.status, AIJobStatus.completed);
      expect(result.resultAssetUrl, startsWith(_dataUriPrefix('image/png')));
      expect(paths, ['/v1/chat/completions']);
    },
  );

  test(
    'uses Responses image generation for local text-to-image providers',
    () async {
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        expect(request.url.path, '/v1/responses');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['model'], 'wither');
        expect(body['input'], 'a photorealistic jet');
        expect(body['tools'], [
          {'type': 'image_generation'},
        ]);
        return http.Response(
          jsonEncode({
            'output': [
              {
                'type': 'image_generation_call',
                'result': base64Encode([7, 8, 9]),
              },
            ],
          }),
          200,
        );
      });

      final now = DateTime.now();
      final result =
          await AIService(
            BackendConfig(
              openAiApiKey: _testKey(),
              openAiBaseUrl: 'http://localhost:20128/v1',
              openAiModel: 'wither',
              openAiImageModel: 'wither',
              imageApiMode: ImageApiMode.responses,
            ),

            client,
            false,
          ).executeJob(
            AIJob(
              id: 'local-responses-image-job',
              projectId: 'project',
              capability: AICapability.textToImage,
              prompt: 'a photorealistic jet',
              status: AIJobStatus.processing,
              createdAt: now,
              updatedAt: now,
            ),
            const [],
          );

      expect(result.status, AIJobStatus.completed);
      expect(result.resultAssetUrl, startsWith(_dataUriPrefix('image/png')));
      expect(paths, ['/v1/responses']);
    },
  );

  test('auto uses Responses first for arbitrary image models', () async {
    final paths = <String>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      expect(request.url.path, '/v1/responses');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['model'], 'custom-9router-image-combo');
      return http.Response(
        jsonEncode({
          'output': [
            {
              'type': 'image_generation_call',
              'result': base64Encode([6, 7, 8]),
            },
          ],
        }),
        200,
      );
    });

    final now = DateTime.now();
    final result =
        await AIService(
          BackendConfig(
            openAiApiKey: _testKey(),
            openAiBaseUrl: 'https://example.test/v1',
            openAiModel: 'unused-chat-model',
            openAiImageModel: 'custom-9router-image-combo',
          ),
          client,
          false,
        ).executeJob(
          AIJob(
            id: 'auto-responses-image-job',
            projectId: 'project',
            capability: AICapability.textToImage,
            prompt: 'a photorealistic jet',
            status: AIJobStatus.processing,
            createdAt: now,
            updatedAt: now,
          ),
          const [],
        );

    expect(result.status, AIJobStatus.completed);
    expect(paths, ['/v1/responses']);
  });

  test('uses IPv4 loopback for web localhost image generation', () async {
    final client = MockClient((request) async {
      expect(request.url.host, '127.0.0.1');
      expect(request.url.path, '/v1/responses');
      return http.Response(
        jsonEncode({
          'output': [
            {
              'type': 'image_generation_call',
              'result': base64Encode([1, 2, 3]),
            },
          ],
        }),
        200,
      );
    });

    final now = DateTime.now();
    final result =
        await AIService(
          BackendConfig(
            openAiApiKey: _testKey(),
            openAiBaseUrl: 'http://localhost:20128/v1',
            openAiModel: 'wither',
            openAiImageModel: 'wither',
            imageApiMode: ImageApiMode.responses,
          ),
          client,
          true,
        ).executeJob(
          AIJob(
            id: 'web-localhost-image-job',
            projectId: 'project',
            capability: AICapability.textToImage,
            prompt: 'a photorealistic jet',
            status: AIJobStatus.processing,
            createdAt: now,
            updatedAt: now,
          ),
          const [],
        );

    expect(result.status, AIJobStatus.completed);
  });

  test('auto falls back for arbitrary chat-backed image models', () async {
    final paths = <String>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      if (request.url.path.endsWith('/responses') ||
          request.url.path.endsWith('/images/generations')) {
        return http.Response(
          jsonEncode({
            'error': {'message': 'model does not support image generation'},
          }),
          400,
        );
      }

      expect(request.url.path, '/v1/chat/completions');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['model'], 'custom-9router-image-combo');
      expect(body['modalities'], ['text', 'image']);
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content': [
                  {
                    'type': 'image_url',
                    'image_url': {
                      'url': _dataUri('image/png', [1, 2, 3]),
                    },
                  },
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final now = DateTime.now();
    final result =
        await AIService(
          BackendConfig(
            openAiApiKey: _testKey(),
            openAiBaseUrl: 'https://example.test/v1',
            openAiModel: 'gpt-4o-mini',
            openAiImageModel: 'custom-9router-image-combo',
          ),
          client,
          true,
        ).executeJob(
          AIJob(
            id: 'chat-backed-image-job',
            projectId: 'project',
            capability: AICapability.textToImage,
            prompt: 'a photorealistic jet',
            status: AIJobStatus.processing,
            createdAt: now,
            updatedAt: now,
          ),
          const [],
        );

    expect(result.status, AIJobStatus.completed);
    expect(result.resultAssetUrl, startsWith(_dataUriPrefix('image/png')));
    expect(paths, ['/v1/responses', '/v1/chat/completions']);
  });

  test('extracts markdown image URLs from chat-backed image responses', () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/images/generations')) {
        return http.Response(
          jsonEncode({
            'error': {
              'message': '[openai-compatible-chat] images use chat output',
            },
          }),
          400,
        );
      }
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content':
                    'Generated image: ![Generated image](https://images.example.test/result.png)',
              },
            },
          ],
        }),
        200,
      );
    });

    final now = DateTime.now();
    final result =
        await AIService(
          BackendConfig(
            openAiApiKey: _testKey(),
            openAiBaseUrl: 'https://example.test/v1',
            openAiModel: 'gpt-4o-mini',
            openAiImageModel: 'custom-9router-image-combo',
          ),
          client,
          true,
        ).executeJob(
          AIJob(
            id: 'markdown-chat-image-job',
            projectId: 'project',
            capability: AICapability.textToImage,
            prompt: 'a photorealistic jet',
            status: AIJobStatus.processing,
            createdAt: now,
            updatedAt: now,
          ),
          const [],
        );

    expect(result.status, AIJobStatus.completed);
    expect(result.resultAssetUrl, 'https://images.example.test/result.png');
  });

  test('extracts inline base64 image data from chat responses', () async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/images/generations')) {
        return http.Response(
          jsonEncode({
            'error': {'message': '[openai-compatible-chat] use chat output'},
          }),
          400,
        );
      }
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content': [
                  {
                    'type': 'image',
                    'inline_data': {
                      'mime_type': 'image/jpeg',
                      'data': base64Encode([4, 5, 6]),
                    },
                  },
                ],
              },
            },
          ],
        }),
        200,
      );
    });

    final now = DateTime.now();
    final result =
        await AIService(
          BackendConfig(
            openAiApiKey: _testKey(),
            openAiBaseUrl: 'https://example.test/v1',
            openAiModel: 'gpt-4o-mini',
            openAiImageModel: 'custom-9router-image-combo',
          ),
          client,
          true,
        ).executeJob(
          AIJob(
            id: 'inline-chat-image-job',
            projectId: 'project',
            capability: AICapability.textToImage,
            prompt: 'a photorealistic jet',
            status: AIJobStatus.processing,
            createdAt: now,
            updatedAt: now,
          ),
          const [],
        );

    expect(result.status, AIJobStatus.completed);
    expect(result.resultAssetUrl, startsWith(_dataUriPrefix('image/jpeg')));
  });

  test('keeps provider HTTP 400 as a failed generation', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/images/generations');
      return http.Response(
        jsonEncode({
          'error': {'message': 'model does not support image generation'},
        }),
        400,
      );
    });

    final now = DateTime.now();
    final result =
        await AIService(
          BackendConfig(
            openAiApiKey: _testKey(),
            openAiBaseUrl: 'https://example.test/v1',
            openAiModel: 'chat-only-model',
            imageApiMode: ImageApiMode.imagesGenerations,
          ),
          client,
          true,
        ).executeJob(
          AIJob(
            id: 'failed-text-job',
            projectId: 'project',
            capability: AICapability.textToImage,
            prompt: 'a photorealistic jet',
            status: AIJobStatus.processing,
            createdAt: now,
            updatedAt: now,
          ),
          const [],
        );

    expect(result.status, AIJobStatus.failed);
    expect(result.isSimulated, isFalse);
    expect(
      result.errorMessage,
      contains('model does not support image generation'),
    );
    expect(result.errorMessage, isNot(contains(_testKey())));
  });

  test('maps browser fetch failures without retrying another route', () async {
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      throw http.ClientException('Failed to fetch');
    });

    final result = await AIService(
      BackendConfig(
        openAiApiKey: _testKey(),
        openAiBaseUrl: 'https://example.test/v1',
        openAiModel: 'wither',
      ),
      client,
      true,
    ).executeJob(job(), const []);

    expect(requests, 1);
    expect(result.status, AIJobStatus.failed);
    expect(result.isSimulated, isFalse);
    expect(result.errorMessage, contains('CORS'));
    expect(result.errorMessage, isNot(contains(_testKey())));
  });
}
